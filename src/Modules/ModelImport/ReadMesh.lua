--!native
--!optimize 2
-- Reads the triangles of a 3D model file: .stl (both kinds) or .obj

export type Mesh = {
    -- Where each vertex is. The longest side of the model is 1 long, and its center is at 0.
    X: {number},
    Y: {number},
    Z: {number},
    Corners: {number}, -- The vertices of every triangle, 3 for each
    Size: vector,
    -- For every triangle, whether it's part of a flat surface that has to stay as it is, and isn't one of
    -- the many small ones that something round is made of
    IsFirm: {boolean}?,
}

-- The error that is raised if there's something wrong with the file
export type Failure = { Problem: string }

-- What a file is read into first. Corners aren't shared yet, so the same point is in there many times.
type Source = {
    CornerCount: number,
    GetCorner: (index: number)->(number, number, number),
}

local STL_HEADER_LENGTH = 84
local STL_TRIANGLE_LENGTH = 50
local STL_NORMAL_LENGTH = 12

-- Points are the same one if they are in the same cell of a grid with this many cells to a side.
-- 3 of these numbers have to fit in one that is still exact, so no more than 17 bits.
local EXACT_GRID = 2^17
-- Very large models get a rough grid, which takes away most of what would be simplified after it
local LARGE_TRIANGLE_COUNT = 400_000
local LARGE_GRID = 2^9

local NO_MODEL = "There's no 3D model in it"
local MIN_CORNER_COUNT = 3 * 4 -- Four triangles is the least that has an inside

--- Stops with something that can be told to the user
local function Fail(problem: string): never
    error({ Problem = problem })
end

local function ReadBinaryStl(contents: string): Source?
    if #contents < STL_HEADER_LENGTH then return nil end
    local data = buffer.fromstring(contents)
    local triangle_count = buffer.readu32(data, STL_HEADER_LENGTH - 4)
    if triangle_count == 0 or STL_HEADER_LENGTH + triangle_count * STL_TRIANGLE_LENGTH > #contents then return nil end

    return {
        CornerCount = triangle_count * 3,
        GetCorner = function(index: number)
            index -= 1
            local offset = STL_HEADER_LENGTH + (index // 3) * STL_TRIANGLE_LENGTH + STL_NORMAL_LENGTH + (index % 3) * 12
            return buffer.readf32(data, offset), buffer.readf32(data, offset + 4), buffer.readf32(data, offset + 8)
        end,
    }
end

local function ReadTextStl(contents: string, pause: ()->()): Source?
    local coordinates = {}
    for x, y, z in contents:gmatch("[vV][eE][rR][tT][eE][xX]%s+(%S+)%s+(%S+)%s+(%S+)") do
        local i = #coordinates
        coordinates[i + 1] = tonumber(x) or 0 / 0
        coordinates[i + 2] = tonumber(y) or 0 / 0
        coordinates[i + 3] = tonumber(z) or 0 / 0
        if i % 3000 == 0 then pause() end
    end

    return {
        CornerCount = #coordinates // 9 * 3,
        GetCorner = function(index: number)
            local i = index * 3
            return coordinates[i - 2], coordinates[i - 1], coordinates[i]
        end,
    }
end

--- Cuts a flat polygon with any outline into triangles. `add` is called with the 3 corners of each.
local function CutPolygon(points: {number}, X: {number}, Y: {number}, Z: {number}, add: (number, number, number)->())
    local count = #points
    if count == 3 then
        add(points[1], points[2], points[3])
        return
    end

    -- Which way it faces. The largest part of that is the direction to look at it from.
    local nx, ny, nz = 0, 0, 0
    for i, a in points do
        local b = points[i % count + 1]
        nx += (Y[a] - Y[b]) * (Z[a] + Z[b])
        ny += (Z[a] - Z[b]) * (X[a] + X[b])
        nz += (X[a] - X[b]) * (Y[a] + Y[b])
    end
    local U, V, facing = X, Y, nz
    if math.abs(nx) >= math.abs(ny) and math.abs(nx) >= math.abs(nz) then
        U, V, facing = Y, Z, nx
    elseif math.abs(ny) >= math.abs(nz) then
        U, V, facing = Z, X, ny
    end
    local turn = if facing < 0 then -1 else 1

    local function GetArea(a: number, b: number, c: number): number
        return ((U[b] - U[a]) * (V[c] - V[a]) - (V[b] - V[a]) * (U[c] - U[a])) * turn
    end

    -- Cut off one corner after another, each time one that has no other corner of the polygon in it
    local left = table.clone(points)
    while #left > 3 do
        local best = 1 -- If there is none, it crosses itself, and there is no right answer
        for i = 1, #left do
            local a, b, c = left[(i - 2) % #left + 1], left[i], left[i % #left + 1]
            local area = GetArea(a, b, c)
            if area < 0 then continue end
            local is_free = true
            for _, p in left do
                if p == a or p == b or p == c then continue end
                if GetArea(a, b, p) > 0 and GetArea(b, c, p) > 0 and GetArea(c, a, p) > 0 then
                    is_free = false
                    break
                end
            end
            if is_free then
                best = i
                if area > 0 then break end -- A corner on a straight line only goes if there's no other
            end
        end
        add(left[(best - 2) % #left + 1], left[best], left[best % #left + 1])
        table.remove(left, best)
    end
    add(left[1], left[2], left[3])
end

local function ReadObj(contents: string, pause: ()->()): Source?
    if contents:find("\\\r?\n") then
        contents = contents:gsub("\\\r?\n", " ") -- A line that goes on in the next one
    end

    local X, Y, Z = {}, {}, {}
    local corners = {}
    local function Add(a: number, b: number, c: number)
        table.insert(corners, a)
        table.insert(corners, b)
        table.insert(corners, c)
    end

    local line_count = 0
    for line in contents:gmatch("[^\r\n]+") do
        line_count += 1
        if line_count % 1000 == 0 then pause() end

        local kind = line:match("^%s*(%a+)%s")
        if kind == "v" then
            local x, y, z = line:match("v%s+(%S+)%s+(%S+)%s+(%S+)")
            table.insert(X, tonumber(x) or 0 / 0)
            table.insert(Y, tonumber(y) or 0 / 0)
            table.insert(Z, tonumber(z) or 0 / 0)
        elseif kind == "f" then
            local points = {}
            for index in line:gmatch("%s(%-?%d+)") do
                local vertex = tonumber(index) :: number
                if vertex < 0 then vertex += #X + 1 end -- Counted back from the last one
                if not X[vertex] then Fail("It has a face with a corner that doesn't exist") end
                if points[#points] ~= vertex then table.insert(points, vertex) end
            end
            if #points > 1 and points[1] == points[#points] then table.remove(points) end
            if #points >= 3 then CutPolygon(points, X, Y, Z, Add) end
        end
    end

    return {
        CornerCount = #corners,
        GetCorner = function(index: number)
            local vertex = corners[index]
            return X[vertex], Y[vertex], Z[vertex]
        end,
    }
end

--- Puts corners in the same place together, and scales the model
local function CreateMesh(source: Source, pause: ()->()): Mesh
    local GetCorner, corner_count = source.GetCorner, source.CornerCount
    if corner_count < MIN_CORNER_COUNT then Fail(NO_MODEL) end

    local min_x, min_y, min_z = math.huge, math.huge, math.huge
    local max_x, max_y, max_z = -math.huge, -math.huge, -math.huge
    for i = 1, corner_count do
        local x, y, z = GetCorner(i)
        if not (math.abs(x) < 1e30 and math.abs(y) < 1e30 and math.abs(z) < 1e30) then
            Fail("It has something in it that isn't a number")
        end
        min_x, min_y, min_z = math.min(min_x, x), math.min(min_y, y), math.min(min_z, z)
        max_x, max_y, max_z = math.max(max_x, x), math.max(max_y, y), math.max(max_z, z)
        if i % 3000 == 0 then pause() end
    end
    local longest = math.max(max_x - min_x, max_y - min_y, max_z - min_z)
    if not (longest > 0) then Fail("All of it is in one place") end
    local center_x, center_y, center_z = (min_x + max_x) / 2, (min_y + max_y) / 2, (min_z + max_z) / 2

    local grid = if corner_count > LARGE_TRIANGLE_COUNT * 3 then LARGE_GRID else EXACT_GRID
    local cells_per_unit = (grid - 1) / longest

    local X, Y, Z, corners = {}, {}, {}, {}
    local vertex_at: {[number]: number} = {}
    local vertex_count = 0
    local function GetVertex(x: number, y: number, z: number): number
        local cell = (math.round((x - min_x) * cells_per_unit) * EXACT_GRID
            + math.round((y - min_y) * cells_per_unit)) * EXACT_GRID
            + math.round((z - min_z) * cells_per_unit)
        local vertex = vertex_at[cell]
        if not vertex then
            vertex_count += 1
            vertex = vertex_count
            vertex_at[cell] = vertex
            X[vertex], Y[vertex], Z[vertex] = (x - center_x) / longest, (y - center_y) / longest, (z - center_z) / longest
        end
        return vertex
    end

    local volume = 0
    for i = 1, corner_count, 3 do
        local a, b, c = GetVertex(GetCorner(i)), GetVertex(GetCorner(i + 1)), GetVertex(GetCorner(i + 2))
        if a ~= b and b ~= c and c ~= a then
            local count = #corners
            corners[count + 1], corners[count + 2], corners[count + 3] = a, b, c
            volume += X[a] * (Y[b] * Z[c] - Z[b] * Y[c]) + Y[a] * (Z[b] * X[c] - X[b] * Z[c]) + Z[a] * (X[b] * Y[c] - Y[b] * X[c])
        end
        if i % 1000 == 1 then pause() end
    end
    if #corners < MIN_CORNER_COUNT then Fail(NO_MODEL) end

    if volume < 0 then -- Inside out
        for i = 1, #corners, 3 do
            corners[i], corners[i + 1] = corners[i + 1], corners[i]
        end
    end

    return {
        X = X,
        Y = Y,
        Z = Z,
        Corners = corners,
        Size = vector.create((max_x - min_x) / longest, (max_y - min_y) / longest, (max_z - min_z) / longest),
    }
end

--- If there's no model in the file, it raises an error of the type `Failure`. `pause` is called now and
--- then, as reading a large file takes a while. Also returns whether up is Z in it, and not Y.
return function(file_name: string, contents: string, pause: ()->()): (Mesh, boolean)
    local extension = (file_name:match("%.(%w+)$") or ""):lower()
    if extension == "obj" then
        return CreateMesh(ReadObj(contents, pause) :: Source, pause), false
    elseif extension == "stl" then
        -- Files of the binary kind can start with "solid" too, so the length is what tells them apart
        return CreateMesh(ReadBinaryStl(contents) or ReadTextStl(contents, pause) :: Source, pause), true
    end
    Fail("Only .stl and .obj files can be read")
end
