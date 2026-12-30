--!native
--!optimize 2
-- Takes triangles away from a mesh, those that matter least for its shape first.
--
-- It joins the two ends of an edge into one vertex, again and again. What an edge costs is how far that
-- moves the surface, times how much surface that is. (This is Garland and Heckbert's "quadric error
-- metrics", which most 3D programs use.)
local ReadMesh = require(script.Parent.ReadMesh)

export type Simplifier = {
    GetTriangleCount: ()->number,
    -- Can end up with a few less, or with more if there's no way to take that many away
    ReduceTo: (triangle_count: number)->(),
    -- Takes away everything that costs less than that
    ReduceBy: (max_cost: number)->(),
    GetMesh: ()->ReadMesh.Mesh,
}

local NUMBERS_PER_VERTEX = 10 -- For the cost of moving it: half of a symmetric 4x4 matrix
local FIRM_WEIGHT = 1e6 -- How much more a flat surface that has to stay as it is counts
local BORDER_WEIGHT = 10 -- How much more the outer edge of an open surface counts
local LENGTH_WEIGHT = 1e-9 -- So that short edges go first where all are free, as on a flat surface
local MIN_NORMAL_MATCH = 0.2 -- A triangle that would turn further than this is one that flips over
local MIN_HEIGHT = 1e-5 -- Of a triangle. Below this there's no telling which way it faces.
local VERTEX_BITS = 2^26

return function(mesh: ReadMesh.Mesh, pause: ()->()): Simplifier
    local X, Y, Z = table.clone(mesh.X), table.clone(mesh.Y), table.clone(mesh.Z)
    local corners = table.clone(mesh.Corners)
    local vertex_count = #X
    local triangle_count = #corners // 3
    local is_gone = table.create(triangle_count, false)
    local version = table.create(vertex_count, 0) -- Goes up when the vertex changes
    local triangles_of: {{number}} = table.create(vertex_count)
    local quadrics = table.create(vertex_count * NUMBERS_PER_VERTEX, 0)
    local can_flip = false

    for vertex = 1, vertex_count do
        triangles_of[vertex] = {}
    end

    local function AddPlane(vertex: number, a: number, b: number, c: number, d: number, weight: number)
        local q = (vertex - 1) * NUMBERS_PER_VERTEX
        quadrics[q + 1] += a * a * weight
        quadrics[q + 2] += a * b * weight
        quadrics[q + 3] += a * c * weight
        quadrics[q + 4] += a * d * weight
        quadrics[q + 5] += b * b * weight
        quadrics[q + 6] += b * c * weight
        quadrics[q + 7] += b * d * weight
        quadrics[q + 8] += c * c * weight
        quadrics[q + 9] += c * d * weight
        quadrics[q + 10] += d * d * weight
    end

    ----==== The edges, the cheapest one always first (a binary heap) ====----
    local heap_cost: {number}, heap_a: {number}, heap_b: {number}, heap_version: {number} = {}, {}, {}, {}
    local heap_size = 0

    local function Push(cost: number, a: number, b: number)
        heap_size += 1
        local i = heap_size
        while i > 1 do
            local above = i // 2
            if heap_cost[above] <= cost then break end
            heap_cost[i], heap_a[i], heap_b[i], heap_version[i] = heap_cost[above], heap_a[above], heap_b[above], heap_version[above]
            i = above
        end
        heap_cost[i], heap_a[i], heap_b[i], heap_version[i] = cost, a, b, version[a] + version[b]
    end

    local function Pop(): (number, number, number)
        local a, b, edge_version = heap_a[1], heap_b[1], heap_version[1]
        local cost, last_a, last_b, last_version = heap_cost[heap_size], heap_a[heap_size], heap_b[heap_size], heap_version[heap_size]
        heap_size -= 1
        local i = 1
        while true do
            local below = i * 2
            if below > heap_size then break end
            if below < heap_size and heap_cost[below + 1] < heap_cost[below] then below += 1 end
            if heap_cost[below] >= cost then break end
            heap_cost[i], heap_a[i], heap_b[i], heap_version[i] = heap_cost[below], heap_a[below], heap_b[below], heap_version[below]
            i = below
        end
        heap_cost[i], heap_a[i], heap_b[i], heap_version[i] = cost, last_a, last_b, last_version
        return a, b, edge_version
    end

    ----==== Joining two vertices ====----
    --- Returns what it costs, and the best place for the vertex that both become
    local function GetBestPlace(a: number, b: number): (number, number, number, number)
        local p, q = (a - 1) * NUMBERS_PER_VERTEX, (b - 1) * NUMBERS_PER_VERTEX
        local aa, ab, ac, ad = quadrics[p + 1] + quadrics[q + 1], quadrics[p + 2] + quadrics[q + 2], quadrics[p + 3] + quadrics[q + 3], quadrics[p + 4] + quadrics[q + 4]
        local bb, bc, bd = quadrics[p + 5] + quadrics[q + 5], quadrics[p + 6] + quadrics[q + 6], quadrics[p + 7] + quadrics[q + 7]
        local cc, cd, dd = quadrics[p + 8] + quadrics[q + 8], quadrics[p + 9] + quadrics[q + 9], quadrics[p + 10] + quadrics[q + 10]

        local function GetCost(x: number, y: number, z: number): number
            return x * (aa * x + 2 * (ab * y + ac * z + ad)) + y * (bb * y + 2 * (bc * z + bd)) + z * (cc * z + 2 * cd) + dd
        end

        local ax, ay, az, bx, by, bz = X[a], Y[a], Z[a], X[b], Y[b], Z[b]
        local dx, dy, dz = bx - ax, by - ay, bz - az
        local length_squared = dx * dx + dy * dy + dz * dz
        local length_cost = length_squared * LENGTH_WEIGHT

        -- Three surfaces that meet have one point in common. On a flat surface or a straight edge there
        -- isn't one, and one of the ends is at least exactly on it.
        local m1, m2, m3 = bb * cc - bc * bc, ac * bc - ab * cc, ab * bc - ac * bb
        local determinant = aa * m1 + ab * m2 + ac * m3
        local total = aa + bb + cc
        if determinant > total * total * total * 1e-4 then
            local x = -(m1 * ad + m2 * bd + m3 * cd) / determinant
            local y = -(m2 * ad + (aa * cc - ac * ac) * bd + (ab * ac - aa * bc) * cd) / determinant
            local z = -(m3 * ad + (ab * ac - aa * bc) * bd + (aa * bb - ab * ab) * cd) / determinant
            local mx, my, mz = x - (ax + bx) / 2, y - (ay + by) / 2, z - (az + bz) / 2
            if mx * mx + my * my + mz * mz <= length_squared * 4 then
                return math.max(GetCost(x, y, z), 0) + length_cost, x, y, z
            end
        end

        local cost_a, cost_b = GetCost(ax, ay, az), GetCost(bx, by, bz)
        local mx, my, mz = (ax + bx) / 2, (ay + by) / 2, (az + bz) / 2
        local cost_middle = GetCost(mx, my, mz)
        if cost_middle < math.min(cost_a, cost_b) * 0.9 then
            return math.max(cost_middle, 0) + length_cost, mx, my, mz
        elseif cost_a <= cost_b then
            return math.max(cost_a, 0) + length_cost, ax, ay, az
        end
        return math.max(cost_b, 0) + length_cost, bx, by, bz
    end

    --- Whether a triangle at `vertex` would flip over if that moved. Those at `other` too go away anyway.
    local function WouldFlip(vertex: number, other: number, x: number, y: number, z: number): boolean
        for _, triangle in triangles_of[vertex] do
            if is_gone[triangle] then continue end
            local i = triangle * 3
            local a, b, c = corners[i - 2], corners[i - 1], corners[i]
            if a == other or b == other or c == other then continue end
            if b == vertex then a, b, c = b, c, a elseif c == vertex then a, b, c = c, a, b end

            local bx, by, bz, cx, cy, cz = X[b], Y[b], Z[b], X[c], Y[c], Z[c]
            local ex, ey, ez = cx - bx, cy - by, cz - bz
            local ox, oy, oz = X[vertex] - bx, Y[vertex] - by, Z[vertex] - bz
            local nx, ny, nz = x - bx, y - by, z - bz
            local old_x, old_y, old_z = ey * oz - ez * oy, ez * ox - ex * oz, ex * oy - ey * ox
            local new_x, new_y, new_z = ey * nz - ez * ny, ez * nx - ex * nz, ex * ny - ey * nx
            local old_length = math.sqrt(old_x * old_x + old_y * old_y + old_z * old_z)
            local new_length = math.sqrt(new_x * new_x + new_y * new_y + new_z * new_z)
            local edge_length = math.sqrt(ex * ex + ey * ey + ez * ez)
            if old_length < edge_length * MIN_HEIGHT then continue end -- It had no direction to begin with
            if new_length < edge_length * MIN_HEIGHT then return true end
            if old_x * new_x + old_y * new_y + old_z * new_z < MIN_NORMAL_MATCH * old_length * new_length then return true end
        end
        return false
    end

    --- Both become `a`
    local function Join(a: number, b: number, x: number, y: number, z: number)
        X[a], Y[a], Z[a] = x, y, z
        version[a] += 1
        version[b] += 1
        local p, q = (a - 1) * NUMBERS_PER_VERTEX, (b - 1) * NUMBERS_PER_VERTEX
        for i = 1, NUMBERS_PER_VERTEX do
            quadrics[p + i] += quadrics[q + i]
        end

        for _, triangle in triangles_of[b] do
            for i = triangle * 3 - 2, triangle * 3 do
                if corners[i] == b then corners[i] = a end
            end
            table.insert(triangles_of[a], triangle)
        end
        triangles_of[b] = {}

        -- Without those that became a line. Two that became the same are what's left of something thin that
        -- got flat: if they're back to back both go, or nothing small would ever disappear.
        local kept: {[number]: number} = {}
        for _, triangle in triangles_of[a] do
            if is_gone[triangle] then continue end
            local i = triangle * 3
            local v1, v2, v3 = corners[i - 2], corners[i - 1], corners[i]
            if v1 == v2 or v2 == v3 or v3 == v1 then
                is_gone[triangle] = true
                triangle_count -= 1
                continue
            end
            if v2 == a then v2, v3 = v3, v1 elseif v3 == a then v2, v3 = v1, v2 end
            local same, reverse = v2 * VERTEX_BITS + v3, v3 * VERTEX_BITS + v2
            if kept[same] then
                is_gone[triangle] = true
                triangle_count -= 1
            elseif kept[reverse] then
                is_gone[triangle] = true
                is_gone[kept[reverse]] = true
                triangle_count -= 2
                kept[reverse] = nil
            else
                kept[same] = triangle
            end
        end

        local triangles = {}
        local is_neighbor: {[number]: boolean} = {}
        for edge, triangle in kept do
            table.insert(triangles, triangle)
            is_neighbor[edge // VERTEX_BITS] = true
            is_neighbor[edge % VERTEX_BITS] = true
        end
        triangles_of[a] = triangles
        for neighbor in is_neighbor do
            Push((GetBestPlace(a, neighbor)), a, neighbor)
        end
    end

    local function PushAllEdges()
        for vertex = 1, vertex_count do
            local is_pushed: {[number]: boolean} = {}
            for _, triangle in triangles_of[vertex] do
                if is_gone[triangle] then continue end
                for i = triangle * 3 - 2, triangle * 3 do
                    local other = corners[i]
                    if other > vertex and not is_pushed[other] then
                        is_pushed[other] = true
                        Push((GetBestPlace(vertex, other)), vertex, other)
                    end
                end
            end
            if vertex % 100 == 0 then pause() end
        end
    end

    ----==== Set up ====----
    do
        local border: {[number]: number} = {} -- Edges that only one triangle has, and which one that is
        for triangle = 1, triangle_count do
            local i = triangle * 3
            local a, b, c = corners[i - 2], corners[i - 1], corners[i]
            table.insert(triangles_of[a], triangle)
            table.insert(triangles_of[b], triangle)
            table.insert(triangles_of[c], triangle)

            local ux, uy, uz = X[b] - X[a], Y[b] - Y[a], Z[b] - Z[a]
            local vx, vy, vz = X[c] - X[a], Y[c] - Y[a], Z[c] - Z[a]
            local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
            local length = math.sqrt(nx * nx + ny * ny + nz * nz)
            if length > 0 then
                nx, ny, nz = nx / length, ny / length, nz / length
                local d = -(nx * X[a] + ny * Y[a] + nz * Z[a])
                local weight = length / 6
                if mesh.IsFirm and mesh.IsFirm[triangle] then weight *= FIRM_WEIGHT end
                AddPlane(a, nx, ny, nz, d, weight)
                AddPlane(b, nx, ny, nz, d, weight)
                AddPlane(c, nx, ny, nz, d, weight)
            end

            for _, edge in { a * VERTEX_BITS + b, b * VERTEX_BITS + c, c * VERTEX_BITS + a } do
                local reverse = edge % VERTEX_BITS * VERTEX_BITS + edge // VERTEX_BITS
                if border[reverse] then border[reverse] = nil else border[edge] = triangle end
            end
            if triangle % 100 == 0 then pause() end
        end

        -- A wall along each of those, so that an open edge keeps its shape
        for edge, triangle in border do
            local a, b = edge // VERTEX_BITS, edge % VERTEX_BITS
            local i = triangle * 3
            local c = corners[i - 2] + corners[i - 1] + corners[i] - a - b
            local ux, uy, uz = X[b] - X[a], Y[b] - Y[a], Z[b] - Z[a]
            local vx, vy, vz = X[c] - X[a], Y[c] - Y[a], Z[c] - Z[a]
            local length_squared = ux * ux + uy * uy + uz * uz
            local along = (ux * vx + uy * vy + uz * vz) / length_squared
            local nx, ny, nz = vx - ux * along, vy - uy * along, vz - uz * along
            local length = math.sqrt(nx * nx + ny * ny + nz * nz)
            if not (length > 0) then continue end
            nx, ny, nz = nx / length, ny / length, nz / length
            local d = -(nx * X[a] + ny * Y[a] + nz * Z[a])
            AddPlane(a, nx, ny, nz, d, length_squared * BORDER_WEIGHT)
            AddPlane(b, nx, ny, nz, d, length_squared * BORDER_WEIGHT)
        end
        pause()
        PushAllEdges()
    end

    local simplifier = {}

    function simplifier.GetTriangleCount(): number
        return triangle_count
    end

    local function Reduce(wanted_count: number, max_cost: number)
        local round = 0
        while triangle_count > wanted_count do
            if heap_size == 0 then
                -- All that's left would flip something over. Better that than a model that is too large.
                if can_flip or max_cost < math.huge then return end
                can_flip = true
                PushAllEdges()
                if heap_size == 0 then return end
            end
            round += 1
            if round % 30 == 0 then pause() end

            if heap_cost[1] > max_cost then return end
            local a, b, edge_version = Pop()
            if version[a] + version[b] ~= edge_version then continue end -- One of them changed since
            local _, x, y, z = GetBestPlace(a, b)
            if not can_flip and (WouldFlip(a, b, x, y, z) or WouldFlip(b, a, x, y, z)) then continue end
            Join(a, b, x, y, z)
        end
    end

    function simplifier.ReduceTo(wanted_count: number)
        Reduce(wanted_count, math.huge)
    end

    function simplifier.ReduceBy(max_cost: number)
        Reduce(0, max_cost)
    end

    function simplifier.GetMesh(): ReadMesh.Mesh
        local new = { X = {}, Y = {}, Z = {}, Corners = {}, Size = mesh.Size, IsFirm = {} }
        local new_vertex: {[number]: number} = {}
        for triangle, gone in is_gone do
            if gone then continue end
            table.insert(new.IsFirm, mesh.IsFirm ~= nil and mesh.IsFirm[triangle])
            for i = triangle * 3 - 2, triangle * 3 do
                local vertex = corners[i]
                if not new_vertex[vertex] then
                    table.insert(new.X, X[vertex])
                    table.insert(new.Y, Y[vertex])
                    table.insert(new.Z, Z[vertex])
                    new_vertex[vertex] = #new.X
                end
                table.insert(new.Corners, new_vertex[vertex])
            end
        end
        return new
    end

    return simplifier
end
