--!native
--!optimize 2
-- Covers the surface of a mesh with thin plates: blocks for what is rectangular, and wedges for the rest.
-- Triangles next to each other that form one flat surface are covered together, as that takes fewer.
-- What sticks out of a surface as a box becomes one solid block, and the surface goes on underneath it.
local Pieces = require(script.Parent.Pieces)
local ReadMesh = require(script.Parent.ReadMesh)

type Piece = Pieces.Piece

local FLAT_NORMAL_MATCH = math.cos(math.rad(1.5)) -- How much of a bend still counts as flat
local FLAT_DISTANCE = 0.0015 -- And how far a corner can be from the surface
local MAX_DIRECTIONS = 6 -- How many ways to turn a surface are tried
local DIRECTION_STEP = math.rad(1) -- Directions closer together than this are the same
local MIN_SHARP_BEND = math.cos(math.rad(28)) -- A surface that bends more than this at its edges isn't round
local MIN_SHARP_SHARE = 0.5 -- How much of its outline has to be like that
local MIN_FIRM_SHARE = 0.1 -- How much there has to be of it, compared to the round surface it's on
local WIDE = 0.1 -- Compared to the model. Something this wide is a flat surface, whatever is around it.
local MAX_SKEW = 0.03 -- Of two surfaces that count as at a right angle: the cosine of the angle between them
local BOX_TOLERANCE = 0.02 -- How much a box can be off, as a share of its size
local MAX_BOX_TRIANGLES = 200 -- A box needs only 12, but its sides can be cut up
local VERTEX_BITS = 2^26
-- What is left out compared to the tolerance: anything with less surface than a square with sides this many times as long
local SMALLEST_SURFACE = 2
local SMALLEST_ROUND = 4 -- Something round is all sides of a thing together, so it has more of it
local TOLERANCE_SHARE = 0.25 -- Of how wide a surface is. More would make narrow ones disappear.
local ROUND_TOLERANCE_SHARE = 0.05

--- Part of the outline of a flat surface. Seen from outside, the surface is on the left of it.
type Edge = { X1: number, Y1: number, X2: number, Y2: number }

--- What is between two heights and two lines. `L` is on the left, `R` on the right, 1 at the bottom, 2 at the top.
type Trapezoid = { Y1: number, Y2: number, L1: number, L2: number, R1: number, R2: number, GoesOn: boolean }

--- A rectangle, or half of one. It has a right angle at X, Y, and goes from there to both sides.
type Shape = { IsWedge: boolean, X: number, Y: number, ToX: number, ToY: number, UpX: number, UpY: number }

--- Cuts what's inside the outline into level strips, each from one corner's height to the next one's.
--- Returns nil if the outline isn't closed.
local function CutIntoTrapezoids(edges: {Edge}, smallest: number): {Trapezoid}?
    -- Heights that are nearly the same become the same, or there'd be a strip in between
    local heights = {}
    for _, edge in edges do
        table.insert(heights, edge.Y1)
    end
    table.sort(heights)
    local levels = {}
    local level_of: {[number]: number} = {}
    for _, height in heights do
        if #levels == 0 or height - levels[#levels] > smallest then
            table.insert(levels, height)
        end
        level_of[height] = #levels
    end

    local finished: {Trapezoid} = {}
    local open: {Trapezoid} = {}
    for level = 1, #levels - 1 do
        local y1, y2 = levels[level], levels[level + 1]

        local sides = {}
        for _, edge in edges do
            local from, to = level_of[edge.Y1], level_of[edge.Y2]
            if from == nil or to == nil then return nil end
            if math.min(from, to) > level or math.max(from, to) <= level then continue end
            local slope = (edge.X2 - edge.X1) / (levels[to] - levels[from])
            local x1 = edge.X1 + slope * (y1 - levels[from])
            table.insert(sides, { x1, x1 + slope * (y2 - y1) })
        end
        if #sides % 2 ~= 0 then return nil end
        table.sort(sides, function(a, b)
            return a[1] + a[2] < b[1] + b[2]
        end)

        local still_open = {}
        for i = 1, #sides, 2 do
            local left, right = sides[i], sides[i + 1]
            local added: Trapezoid = { Y1 = y1, Y2 = y2, L1 = left[1], L2 = left[2], R1 = right[1], R2 = right[2], GoesOn = false }
            if math.max(right[1] - left[1], right[2] - left[2]) < smallest then continue end

            -- The one below it, if both of its sides just go on
            for _, below in open do
                local share = (added.Y2 - added.Y1) / (below.Y2 - below.Y1)
                if math.abs(below.L2 - added.L1) < smallest and math.abs(below.R2 - added.R1) < smallest
                    and math.abs(below.L2 + (below.L2 - below.L1) * share - added.L2) < smallest
                    and math.abs(below.R2 + (below.R2 - below.R1) * share - added.R2) < smallest
                then
                    added.Y1, added.L1, added.R1 = below.Y1, below.L1, below.R1
                    below.GoesOn = true
                    break
                end
            end
            table.insert(still_open, added)
        end
        for _, below in open do
            if not below.GoesOn then table.insert(finished, below) end
        end
        open = still_open
    end
    for _, trapezoid in open do
        table.insert(finished, trapezoid)
    end
    return finished
end

local function AddTriangle(shapes: {Shape}, x1: number, y1: number, x2: number, y2: number, x3: number, y3: number, smallest: number)
    -- Turned so that the longest side is the first one
    local function GetLength(ax: number, ay: number, bx: number, by: number): number
        return (bx - ax) ^ 2 + (by - ay) ^ 2
    end
    local a, b, c = GetLength(x1, y1, x2, y2), GetLength(x2, y2, x3, y3), GetLength(x3, y3, x1, y1)
    if b >= a and b >= c then
        x1, y1, x2, y2, x3, y3 = x2, y2, x3, y3, x1, y1
    elseif c >= a then
        x1, y1, x2, y2, x3, y3 = x3, y3, x1, y1, x2, y2
    end

    -- From the corner across from it straight down to that side: both halves have a right angle there
    local dx, dy = x2 - x1, y2 - y1
    local length = math.sqrt(dx * dx + dy * dy)
    if length < smallest then return end
    dx, dy = dx / length, dy / length
    local along = (x3 - x1) * dx + (y3 - y1) * dy
    local foot_x, foot_y = x1 + dx * along, y1 + dy * along
    local height = math.sqrt((x3 - foot_x) ^ 2 + (y3 - foot_y) ^ 2)
    if height < smallest then return end
    for _, half in { -along, length - along } do
        if math.abs(half) < smallest then continue end
        table.insert(shapes, {
            IsWedge = true,
            X = foot_x, Y = foot_y,
            ToX = dx * half, ToY = dy * half,
            UpX = x3 - foot_x, UpY = y3 - foot_y,
        })
    end
end

--- Blocks and wedges for a trapezoid: a rectangle as wide as it is everywhere, and a wedge on each side
local function AddTrapezoid(shapes: {Shape}, t: Trapezoid, smallest: number)
    local height = t.Y2 - t.Y1
    if height < smallest then return end
    local left, right = math.max(t.L1, t.L2), math.min(t.R1, t.R2)
    if right < left - smallest then
        -- So slanted that no straight line up fits in
        AddTriangle(shapes, t.L1, t.Y1, t.R1, t.Y1, t.R2, t.Y2, smallest)
        AddTriangle(shapes, t.L1, t.Y1, t.R2, t.Y2, t.L2, t.Y2, smallest)
        return
    end

    if right - left > smallest then
        table.insert(shapes, { IsWedge = false, X = left, Y = t.Y1, ToX = right - left, ToY = 0, UpX = 0, UpY = height })
    end
    local function AddSide(x: number, bottom: number, top: number)
        if math.abs(bottom - top) < smallest then return end
        -- The right angle is where it's widest, against the rectangle
        local is_wide_at_bottom = math.abs(bottom - x) > math.abs(top - x)
        table.insert(shapes, {
            IsWedge = true,
            X = x, Y = if is_wide_at_bottom then t.Y1 else t.Y2,
            ToX = (if is_wide_at_bottom then bottom else top) - x, ToY = 0,
            UpX = 0, UpY = if is_wide_at_bottom then height else -height,
        })
    end
    AddSide(left, t.L1, t.L2)
    AddSide(right, t.R1, t.R2)
end

--- The directions that most of the outline goes in, as angles. A quarter turn doesn't make a difference.
local function GetDirections(edges: {Edge}): {number}
    local total_length: {[number]: number} = {} -- Of all edges in nearly the same direction
    local longest: {[number]: number} = {}
    local angle_of: {[number]: number} = {} -- That of the longest one, which is the most exact
    local steps = math.round(math.pi / 2 / DIRECTION_STEP)
    for _, edge in edges do
        local dx, dy = edge.X2 - edge.X1, edge.Y2 - edge.Y1
        local length = math.sqrt(dx * dx + dy * dy)
        local angle = math.atan2(dy, dx) % (math.pi / 2)
        local step = math.round(angle / DIRECTION_STEP) % steps
        if length > (longest[step] or 0) then
            longest[step] = length
            angle_of[step] = angle
        end
        total_length[step] = (total_length[step] or 0) + length
    end
    local directions = {}
    for step in angle_of do
        table.insert(directions, step)
    end
    table.sort(directions, function(a, b)
        return if total_length[a] == total_length[b] then a < b else total_length[a] > total_length[b]
    end)
    for i, step in directions do
        directions[i] = angle_of[step]
    end
    return directions
end

--- The fewest blocks and wedges that cover it, or nil if the outline isn't closed. Turned by the angle that's
--- returned as well.
local function CoverOutline(edges: {Edge}, smallest: number): ({Shape}?, number)
    local best: {Shape}?, best_angle = nil, 0
    for i, angle in GetDirections(edges) do
        if i > MAX_DIRECTIONS then break end
        local cos, sin = math.cos(angle), math.sin(angle)
        local turned = table.create(#edges)
        for j, edge in edges do
            turned[j] = {
                X1 = edge.X1 * cos + edge.Y1 * sin, Y1 = edge.Y1 * cos - edge.X1 * sin,
                X2 = edge.X2 * cos + edge.Y2 * sin, Y2 = edge.Y2 * cos - edge.X2 * sin,
            }
        end
        -- Lying down and standing up
        for quarter = 0, 1 do
            if quarter == 1 then
                for _, edge in turned do
                    edge.X1, edge.Y1, edge.X2, edge.Y2 = edge.Y1, -edge.X1, edge.Y2, -edge.X2
                end
            end
            local trapezoids = CutIntoTrapezoids(turned, smallest)
            if not trapezoids then continue end
            local shapes = {}
            for _, trapezoid in trapezoids do
                AddTrapezoid(shapes, trapezoid, smallest)
            end
            if best == nil or #shapes < #best then
                best, best_angle = shapes, angle + quarter * math.pi / 2
            end
        end
        if best and #best <= 1 then break end
    end
    return best, best_angle
end

--- A flat part of the surface
type Surface = {
    Triangles: {number},
    IsFirm: boolean, -- If not, it's a small part of something round
    Area: number,
    Width: number, -- Roughly, if it's long
    Normal: vector,
    -- Where the 2 directions of the outline are in space
    Origin: vector,
    Right: vector,
    Up: vector,
    Outline: {Edge},
    Holes: {Hole},
    Neighbors: {[Surface]: boolean},
    -- If it isn't firm, all of the round thing it's part of. That only goes all at once, as anything else
    -- would make a hole.
    Round: Group?,
}
type Group = { Area: number, Surfaces: {Surface} }

--- A hole in a surface where the model goes on inwards
type Hole = { Area: number, Edges: {Edge} }

--- A box that is one block
type Solid = { Area: number, Piece: Piece }

export type Plates = {
    IsFirm: {boolean}, -- For each triangle
    -- Returns nil if it takes more than that many. `tolerance` is how far it can be off, compared to the
    -- longest side of the model: with more there are fewer pieces. Nothing gets a side shorter than `smallest`.
    Cover: (tolerance: number, smallest: number, max_pieces: number, pause: ()->())->{Piece}?,
}

return function(mesh: ReadMesh.Mesh, pause: ()->()): Plates
    local X, Y, Z, corners = mesh.X, mesh.Y, mesh.Z, mesh.Corners
    local triangle_count = #corners // 3

    local function GetPoint(vertex: number): vector
        return vector.create(X[vertex], Y[vertex], Z[vertex])
    end

    ----==== What's next to what ====----
    local normals: {vector} = table.create(triangle_count)
    local areas = table.create(triangle_count, 0)
    local triangle_at: {[number]: number} = {} -- By edge, in the direction that the triangle has it
    for triangle = 1, triangle_count do
        local i = triangle * 3
        local a, b, c = corners[i - 2], corners[i - 1], corners[i]
        local point = GetPoint(a)
        local cross = vector.cross(GetPoint(b) - point, GetPoint(c) - point)
        local length = vector.magnitude(cross)
        areas[triangle] = length / 2
        normals[triangle] = if length > 0 then cross / length else vector.zero
        triangle_at[a * VERTEX_BITS + b] = triangle
        triangle_at[b * VERTEX_BITS + c] = triangle
        triangle_at[c * VERTEX_BITS + a] = triangle
        if triangle % 500 == 0 then pause() end
    end

    --- Goes from one triangle to all others that `should_add` returns true for
    local function Collect(first: number, is_done: {[number]: boolean}, should_add: ((triangle: number)->boolean)?): {number}
        local collected = { first }
        is_done[first] = true
        local next_index = 1
        while next_index <= #collected do
            local i = collected[next_index] * 3
            next_index += 1
            local a, b, c = corners[i - 2], corners[i - 1], corners[i]
            for _, edge in { b * VERTEX_BITS + a, c * VERTEX_BITS + b, a * VERTEX_BITS + c } do
                local neighbor = triangle_at[edge]
                if neighbor and not is_done[neighbor] and (not should_add or should_add(neighbor)) then
                    is_done[neighbor] = true
                    table.insert(collected, neighbor)
                end
            end
        end
        return collected
    end

    ----==== Boxes that are loose from the rest ====----
    local solids: {Solid} = {}
    local is_covered: {[number]: boolean} = {}

    local function FindLooseBox(triangles: {number}): Solid?
        local largest, area = triangles[1], 0
        for _, triangle in triangles do
            area += areas[triangle]
            if areas[triangle] > areas[largest] then largest = triangle end
        end
        local up = normals[largest]
        local side: vector? = nil
        for _, triangle in triangles do
            if areas[triangle] > 0 and math.abs(vector.dot(normals[triangle], up)) < MAX_SKEW then
                side = normals[triangle]
                break
            end
        end
        if not side then return nil end
        local right = vector.normalize(vector.cross(up, side))
        local back = vector.cross(right, up)

        local low, high = vector.one * math.huge, vector.one * -math.huge
        for _, triangle in triangles do
            for i = triangle * 3 - 2, triangle * 3 do
                local point = GetPoint(corners[i])
                local place = vector.create(vector.dot(point, right), vector.dot(point, up), vector.dot(point, back))
                low, high = vector.min(low, place), vector.max(high, place)
            end
        end
        local size, middle = high - low, (low + high) / 2
        local center = right * middle.x + up * middle.y + back * middle.z

        -- Measured from its own center: from anywhere else, something with a hole in it can have any volume
        local volume = 0
        for _, triangle in triangles do
            local i = triangle * 3
            local a, b, c = GetPoint(corners[i - 2]) - center, GetPoint(corners[i - 1]) - center, GetPoint(corners[i]) - center
            volume += vector.dot(a, vector.cross(b, c)) / 6
        end
        local box_volume = size.x * size.y * size.z
        if box_volume <= 0 or math.abs(volume / box_volume - 1) > BOX_TOLERANCE then return nil end

        return {
            Area = area,
            Piece = {
                IsWedge = false,
                Center = center,
                Up = up, Back = back,
                Height = size.y, Length = size.z, Width = size.x,
            },
        }
    end

    local is_seen: {[number]: boolean} = {}
    for triangle = 1, triangle_count do
        if triangle % 50 == 0 then pause() end
        if is_seen[triangle] then continue end
        local connected = Collect(triangle, is_seen)
        local box = if #connected <= MAX_BOX_TRIANGLES then FindLooseBox(connected) else nil
        if box then
            table.insert(solids, box)
            for _, covered in connected do
                is_covered[covered] = true
            end
        end
    end

    ----==== The flat surfaces, starting with the largest triangles ====----
    local surfaces: {Surface} = {}
    local surface_of: {[number]: Surface} = {} -- By triangle
    do
        local order = {}
        for triangle = 1, triangle_count do
            if not is_covered[triangle] and areas[triangle] > 0 then table.insert(order, triangle) end
        end
        table.sort(order, function(a, b)
            return if areas[a] == areas[b] then a < b else areas[a] > areas[b]
        end)
        for count, first in order do
            if count % 50 == 0 then pause() end
            if is_covered[first] then continue end

            local normal = normals[first]
            local origin = GetPoint(corners[first * 3 - 2])
            local triangles = Collect(first, is_covered, function(triangle: number): boolean
                -- One without an area has no direction, but it can only be where its neighbor is
                if areas[triangle] > 0 and vector.dot(normals[triangle], normal) < FLAT_NORMAL_MATCH then return false end
                for i = triangle * 3 - 2, triangle * 3 do
                    if math.abs(vector.dot(GetPoint(corners[i]) - origin, normal)) > FLAT_DISTANCE then return false end
                end
                return true
            end)

            local right = vector.normalize(GetPoint(corners[first * 3 - 1]) - origin)
            local surface: Surface = {
                Triangles = triangles,
                IsFirm = true,
                Area = 0,
                Width = 0,
                Normal = normal,
                Origin = origin,
                Right = right,
                Up = vector.cross(normal, right),
                Outline = {},
                Holes = {},
                Neighbors = {},
            }
            for _, triangle in triangles do
                surface.Area += areas[triangle]
                surface_of[triangle] = surface
            end
            table.insert(surfaces, surface)
        end
    end

    local function GetEdge(surface: Surface, a: number, b: number): Edge
        local from, to = GetPoint(a) - surface.Origin, GetPoint(b) - surface.Origin
        return {
            X1 = vector.dot(from, surface.Right), Y1 = vector.dot(from, surface.Up),
            X2 = vector.dot(to, surface.Right), Y2 = vector.dot(to, surface.Up),
        }
    end

    --- Finds the outline of a surface. Holes that something sticks out of aren't part of it: whatever that
    --- is, it hides what's underneath.
    local function FindOutline(surface: Surface)
        local ends: {[number]: {number}} = {} -- For each vertex, where the edges from there go
        local starts = {}
        local perimeter, sharp = 0, 0
        for _, triangle in surface.Triangles do
            local i = triangle * 3
            local a, b, c = corners[i - 2], corners[i - 1], corners[i]
            for _, edge in { a * VERTEX_BITS + b, b * VERTEX_BITS + c, c * VERTEX_BITS + a } do
                local from, to = edge // VERTEX_BITS, edge % VERTEX_BITS
                local neighbor = triangle_at[to * VERTEX_BITS + from]
                if neighbor and surface_of[neighbor] == surface then continue end
                if neighbor and surface_of[neighbor] then surface.Neighbors[surface_of[neighbor]] = true end
                if not ends[from] then
                    ends[from] = {}
                    table.insert(starts, from)
                end
                table.insert(ends[from], to)
                local length = vector.magnitude(GetPoint(to) - GetPoint(from))
                perimeter += length
                if not neighbor or vector.dot(normals[neighbor], surface.Normal) < MIN_SHARP_BEND then sharp += length end
            end
        end
        surface.Width = if perimeter > 0 then 2 * surface.Area / perimeter else 0
        if mesh.IsFirm then
            surface.IsFirm = mesh.IsFirm[surface.Triangles[1]]
        else
            surface.IsFirm = sharp >= perimeter * MIN_SHARP_SHARE or surface.Width >= WIDE
        end

        for _, start in starts do
            while ends[start] and #ends[start] > 0 do
                -- Once around
                local edges = {}
                local area = 0
                local goes_outwards = true
                local from = start
                repeat
                    local to = table.remove(ends[from])
                    if not to then break end
                    local edge = GetEdge(surface, from, to)
                    table.insert(edges, edge)
                    area += (edge.X1 * edge.Y2 - edge.X2 * edge.Y1) / 2

                    local neighbor = triangle_at[to * VERTEX_BITS + from]
                    if neighbor then
                        local i = neighbor * 3
                        local across = GetPoint(corners[i - 2] + corners[i - 1] + corners[i] - from - to)
                        if vector.dot(across - surface.Origin, surface.Normal) < FLAT_DISTANCE then goes_outwards = false end
                    else
                        goes_outwards = false
                    end
                    from = to
                until from == start or not ends[from]

                if area >= 0 then
                    table.move(edges, 1, #edges, #surface.Outline + 1, surface.Outline)
                elseif not goes_outwards then
                    table.insert(surface.Holes, { Area = -area, Edges = edges })
                end
            end
        end
    end
    for i, surface in surfaces do
        if i % 20 == 0 then pause() end
        FindOutline(surface)
    end

    --- All surfaces next to each other that are round, or all that aren't
    local function GetGroups(is_firm: boolean): {Group}
        local groups = {}
        local is_grouped: {[Surface]: boolean} = {}
        for _, first in surfaces do
            if first.IsFirm ~= is_firm or is_grouped[first] then continue end
            local group: Group = { Area = 0, Surfaces = { first } }
            is_grouped[first] = true
            local next_index = 1
            while next_index <= #group.Surfaces do
                local surface = group.Surfaces[next_index]
                next_index += 1
                group.Area += surface.Area
                for neighbor in surface.Neighbors do
                    if neighbor.IsFirm ~= is_firm or is_grouped[neighbor] then continue end
                    is_grouped[neighbor] = true
                    table.insert(group.Surfaces, neighbor)
                end
            end
            table.insert(groups, group)
            pause()
        end
        return groups
    end

    if not mesh.IsFirm then
        -- A few triangles with sharp edges on something large and round are only a sharp bend in that
        local round_of: {[Surface]: Group} = {}
        for _, group in GetGroups(false) do
            for _, surface in group.Surfaces do
                round_of[surface] = group
            end
        end
        for _, group in GetGroups(true) do
            local round_area = 0
            for _, surface in group.Surfaces do
                for neighbor in surface.Neighbors do
                    local round = round_of[neighbor]
                    if round then round_area = math.max(round_area, round.Area) end
                end
            end
            if group.Area < round_area * MIN_FIRM_SHARE then
                for _, surface in group.Surfaces do
                    surface.IsFirm = false
                end
            end
        end
    end
    for _, group in GetGroups(false) do
        for _, surface in group.Surfaces do
            surface.Round = group
        end
    end

    ----==== Boxes that stick out of something ====----
    local is_part_of_box: {[Surface]: boolean} = {}

    --- With this surface as the end of the box
    local function FindBox(top: Surface): Solid?
        if #top.Outline < 4 or #top.Holes > 0 then return nil end
        for neighbor in top.Neighbors do
            if math.abs(vector.dot(neighbor.Normal, top.Normal)) > MAX_SKEW then return nil end
        end
        local shapes, angle = CoverOutline(top.Outline, top.Width * TOLERANCE_SHARE / 4)
        if not shapes or #shapes ~= 1 or shapes[1].IsWedge then return nil end
        local shape = shapes[1]
        local cos, sin = math.cos(angle), math.sin(angle)
        local along, across = top.Right * cos + top.Up * sin, top.Up * cos - top.Right * sin
        local length, width = math.abs(shape.ToX), math.abs(shape.UpY)
        local corner = top.Origin + along * shape.X + across * shape.Y

        -- All sides that go down from there have to be as wide as the box, and equally high
        local depth: number? = nil
        local sides = {}
        local area = top.Area
        for side in top.Neighbors do
            if is_part_of_box[side] then return nil end
            local low, high = math.huge, -math.huge
            for _, triangle in side.Triangles do
                for i = triangle * 3 - 2, triangle * 3 do
                    local distance = vector.dot(top.Origin - GetPoint(corners[i]), top.Normal)
                    low, high = math.min(low, distance), math.max(high, distance)
                end
            end
            if low < -FLAT_DISTANCE then
                if high > FLAT_DISTANCE then return nil end
                continue -- It goes up, so the box only touches it
            end
            local side_width = if math.abs(vector.dot(side.Normal, along)) > 0.7 then width else length
            if math.abs(side.Area / (side_width * high) - 1) > BOX_TOLERANCE * 2 then return nil end
            if depth and math.abs(high / depth - 1) > BOX_TOLERANCE * 2 then return nil end
            depth = depth or high
            area += side.Area
            table.insert(sides, side)
        end
        if not depth or #sides < 2 then return nil end

        for _, side in sides do
            is_part_of_box[side] = true
        end
        is_part_of_box[top] = true
        return {
            Area = area,
            Piece = {
                IsWedge = false,
                Center = corner + (along * length + across * width - top.Normal * depth) / 2,
                Up = across, Back = along,
                Height = width, Length = length, Width = depth,
            },
        }
    end
    for i, surface in surfaces do
        if i % 10 == 0 then pause() end
        local box = if is_part_of_box[surface] then nil else FindBox(surface)
        if box then table.insert(solids, box) end
    end

    local plates = { IsFirm = table.create(triangle_count, true) }
    for triangle, surface in surface_of do
        plates.IsFirm[triangle] = surface.IsFirm
    end

    function plates.Cover(tolerance: number, smallest: number, max_pieces: number, pause: ()->()): {Piece}?
        local pieces: {Piece} = {}
        local smallest_area = (tolerance * SMALLEST_SURFACE) ^ 2

        for _, solid in solids do
            if solid.Area < smallest_area then continue end
            local piece = solid.Piece
            if math.min(piece.Height, piece.Length, piece.Width :: number) < smallest then continue end
            table.insert(pieces, piece)
        end
        if #pieces > max_pieces then return nil end

        for i, surface in surfaces do
            if i % 20 == 0 then pause() end
            if is_part_of_box[surface] then continue end
            local side = math.min(tolerance, surface.Width * TOLERANCE_SHARE)
            if surface.Round then
                if surface.Round.Area < smallest_area * SMALLEST_ROUND then continue end
                side = surface.Width * ROUND_TOLERANCE_SHARE
            elseif surface.Area < smallest_area then
                continue
            end
            side = math.max(side, smallest)

            local outline = surface.Outline
            for _, hole in surface.Holes do
                if hole.Area < smallest_area then continue end
                if outline == surface.Outline then outline = table.clone(outline) end
                table.move(hole.Edges, 1, #hole.Edges, #outline + 1, outline)
            end
            local together, together_angle = CoverOutline(outline, side)

            -- Or each triangle by itself, if that's fewer
            local apart: {{ Shapes: {Shape}, Angle: number }}, apart_count = {}, 0
            if #surface.Triangles > 1 or not together then
                for _, triangle in surface.Triangles do
                    if together and apart_count >= #together then break end
                    local a, b, c = corners[triangle * 3 - 2], corners[triangle * 3 - 1], corners[triangle * 3]
                    local shapes, angle = CoverOutline({ GetEdge(surface, a, b), GetEdge(surface, b, c), GetEdge(surface, c, a) }, side)
                    if not shapes then continue end
                    table.insert(apart, { Shapes = shapes, Angle = angle })
                    apart_count += #shapes
                end
            end
            if together and (#surface.Triangles == 1 or #together <= apart_count) then
                apart = { { Shapes = together, Angle = together_angle } }
            end

            for _, part in apart do
                local cos, sin = math.cos(part.Angle), math.sin(part.Angle)
                local along, across = surface.Right * cos + surface.Up * sin, surface.Up * cos - surface.Right * sin
                for _, shape in part.Shapes do
                    local corner = surface.Origin + along * shape.X + across * shape.Y
                    local to, upwards = along * shape.ToX + across * shape.ToY, along * shape.UpX + across * shape.UpY
                    local length, height = vector.magnitude(to), vector.magnitude(upwards)
                    table.insert(pieces, {
                        IsWedge = shape.IsWedge,
                        Center = corner + (to + upwards) / 2,
                        Up = upwards / height,
                        Back = to / -length, -- The right angle is at the back, so the other way
                        Height = height, Length = length,
                        Outward = surface.Normal,
                    })
                end
            end
            if #pieces > max_pieces then return nil end
        end
        return pieces
    end

    return plates
end
