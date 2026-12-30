--!native
--!optimize 2
-- Fills a mesh with blocks. The space is divided into small cubes, and those with their middle inside the
-- mesh are put together into blocks that are as large as possible. So are those along its thin parts.
local Pieces = require(script.Parent.Pieces)
local ReadMesh = require(script.Parent.ReadMesh)

type Piece = Pieces.Piece

local MIN_CUBES = 4 -- On the longest side
local MAX_CUBES = 110
local MAX_TRIES = 7
local CLOSE_ENOUGH = 0.93 -- Of the number of blocks that's wanted
local MIN_VOTES = 4 -- Of the 6 directions to look in from a cube, how many have to say it's inside
local OUTWARD_VOTE, INWARD_VOTE = 1, 16 -- The number of each is kept in one byte
local THIN_JOIN_STEPS = 2 -- How many cubes something thin goes on for, to reach what is solid
local OFFSET = 0.0137 -- Of a cube. Keeps the middles of cubes away from edges that are at round numbers.

-- The order in which a block grows in the 3 directions
local ORDERS = { { 1, 2, 3 }, { 3, 2, 1 }, { 2, 1, 3 }, { 1, 3, 2 }, { 2, 3, 1 }, { 3, 1, 2 } }

type Grid = {
    Sizes: {number}, -- In cubes, for each direction
    Scales: {number}, -- How many cubes there would be along the longest side of the model
    Steps: {number}, -- How far apart two neighbors are in the buffer
    Cubes: buffer,
}

--- Fills cubes along surfaces that have nothing solid on either side, such as a flag, or a wall that is thinner
--- than a cube. `crossings` has a bit for each side of a cube's middle where the surface goes through it.
local function FillThinParts(cubes: buffer, crossings: buffer, sizes: {number}, steps: {number}, pause: ()->())
    --- The sides are 1 to 6: down and up in the first direction, then in the second, then in the third
    local function GetNeighbor(cube: number, side: number): number?
        local axis = (side + 1) // 2
        local place = cube // steps[axis] % sizes[axis]
        if side % 2 == 1 then return if place > 0 then cube - steps[axis] else nil end
        return if place < sizes[axis] - 1 then cube + steps[axis] else nil
    end

    local thin: {[number]: boolean} = {}
    local filled, is_filled = {}, {}

    for cube = 0, sizes[1] * sizes[2] * sizes[3] - 1 do
        if cube % 2000 == 0 then pause() end
        local crossed = buffer.readu8(crossings, cube)
        if crossed == 0 or buffer.readu8(cubes, cube) == 1 then continue end
        local is_thin, is_alone = false, true
        for side = 1, 6 do
            local neighbor = GetNeighbor(cube, side)
            if neighbor and buffer.readu8(cubes, neighbor) == 1 then
                is_alone = false
            elseif bit32.btest(crossed, bit32.lshift(1, side - 1)) then
                is_thin = true
            end
        end
        if not is_thin then continue end
        thin[cube] = true
        -- Next to something solid it's most likely only the edge of that, a little further than a cube
        if is_alone then
            is_filled[cube] = true
            table.insert(filled, cube)
        end
    end

    local first = 1
    for _ = 1, THIN_JOIN_STEPS do
        local last = #filled
        for i = first, last do
            for side = 1, 6 do
                local neighbor = GetNeighbor(filled[i], side)
                if neighbor and thin[neighbor] and not is_filled[neighbor] then
                    is_filled[neighbor] = true
                    table.insert(filled, neighbor)
                end
            end
        end
        first = last + 1
    end
    for _, cube in filled do
        buffer.writeu8(cubes, cube, 1)
    end
end

--- Which cubes are inside, as 1 in the buffer
local function FillGrid(mesh: ReadMesh.Mesh, cubes: number, pause: ()->()): Grid
    local places = { mesh.X, mesh.Y, mesh.Z }
    local corners = mesh.Corners
    local model_sizes = { mesh.Size.x, mesh.Size.y, mesh.Size.z }
    local sizes, scales = {}, {}
    for axis = 1, 3 do
        -- They are only nearly cubes, so that a whole number of them fits in every direction
        sizes[axis] = math.max(math.round(model_sizes[axis] * cubes), 1)
        scales[axis] = if model_sizes[axis] > 0 then sizes[axis] / model_sizes[axis] else cubes
    end
    local steps = { 1, sizes[1], sizes[1] * sizes[2] }
    local total = sizes[1] * sizes[2] * sizes[3]
    local votes = buffer.create(total)
    local crossings = buffer.create(total)

    -- Look through the model along lines, one for each row of cubes. Going in through the surface counts
    -- up and going out counts down, so models that consist of parts stuck into each other work too.
    -- Where the surface has a hole, a line goes in without coming out, or the other way around. So from each
    -- cube, count what's behind it and what's ahead of it, in all three directions, and most have to agree.
    for axis = 1, 3 do
        local axis_u, axis_v = axis % 3 + 1, (axis + 1) % 3 + 1
        local W, U, V = places[axis], places[axis_u], places[axis_v]
        local size_w, size_u, size_v = sizes[axis], sizes[axis_u], sizes[axis_v]
        local scale_w, scale_u, scale_v = scales[axis], scales[axis_u], scales[axis_v]
        local step_w, step_u, step_v = steps[axis], steps[axis_u], steps[axis_v]
        local changes = buffer.create(total * 2)
        local line_totals = buffer.create(size_u * size_v * 2)

        for i = 1, #corners, 3 do
            if i % 300 == 1 then pause() end
            local a, b, c = corners[i], corners[i + 1], corners[i + 2]
            -- In cubes, from the first one
            local au, av, aw = U[a] * scale_u + size_u / 2, V[a] * scale_v + size_v / 2, W[a] * scale_w + size_w / 2
            local bu, bv, bw = U[b] * scale_u + size_u / 2, V[b] * scale_v + size_v / 2, W[b] * scale_w + size_w / 2
            local cu, cv, cw = U[c] * scale_u + size_u / 2, V[c] * scale_v + size_v / 2, W[c] * scale_w + size_w / 2
            local area = (bu - au) * (cv - av) - (bv - av) * (cu - au)
            if area == 0 then continue end
            local change = if area > 0 then -1 else 1 -- Seen from the end, the surface there faces this way

            for v = math.max(math.floor(math.min(av, bv, cv)) - 1, 0), math.min(math.ceil(math.max(av, bv, cv)), size_v - 1) do
                local middle_v = v + 0.5 + OFFSET
                for u = math.max(math.floor(math.min(au, bu, cu)) - 1, 0), math.min(math.ceil(math.max(au, bu, cu)), size_u - 1) do
                    local middle_u = u + 0.5 + OFFSET * 0.7
                    local share_a = ((bu - middle_u) * (cv - middle_v) - (bv - middle_v) * (cu - middle_u)) / area
                    local share_b = ((cu - middle_u) * (av - middle_v) - (cv - middle_v) * (au - middle_u)) / area
                    local share_c = 1 - share_a - share_b
                    if share_a < 0 or share_b < 0 or share_c < 0 then continue end
                    local depth = aw * share_a + bw * share_b + cw * share_c
                    local line = (v * size_u + u) * 2
                    buffer.writei16(line_totals, line, buffer.readi16(line_totals, line) + change)
                    local cube = math.clamp(math.floor(depth), 0, size_w - 1)
                    local crossed = u * step_u + v * step_v + cube * step_w
                    -- The other cube next to the surface here is the one before it, or the one after
                    local side = if depth - cube < 0.5 then 2 * axis - 2 else 2 * axis - 1
                    buffer.writeu8(crossings, crossed, bit32.bor(buffer.readu8(crossings, crossed), bit32.lshift(1, side)))

                    local first = math.max(math.ceil(depth - 0.5), 0) -- The first cube with its middle after that
                    if first >= size_w then continue end
                    local offset = (u * step_u + v * step_v + first * step_w) * 2
                    buffer.writei16(changes, offset, buffer.readi16(changes, offset) + change)
                end
            end
        end

        for v = 0, size_v - 1 do
            pause()
            for u = 0, size_u - 1 do
                local behind = 0
                local ahead = -buffer.readi16(line_totals, (v * size_u + u) * 2)
                local index = u * step_u + v * step_v
                for _ = 1, size_w do
                    local change = buffer.readi16(changes, index * 2)
                    behind += change
                    ahead += change
                    local vote = 0
                    if behind > 0 then vote += OUTWARD_VOTE elseif behind < 0 then vote += INWARD_VOTE end
                    if ahead > 0 then vote += OUTWARD_VOTE elseif ahead < 0 then vote += INWARD_VOTE end
                    if vote > 0 then buffer.writeu8(votes, index, buffer.readu8(votes, index) + vote) end
                    index += step_w
                end
            end
        end
    end

    for index = 0, total - 1 do
        local vote = buffer.readu8(votes, index)
        -- A part that is inside out is one too, but only if it's closed. What faces inwards can also be the
        -- walls around an open space.
        local is_inside = vote % INWARD_VOTE >= MIN_VOTES or vote == INWARD_VOTE * 6
        buffer.writeu8(votes, index, if is_inside then 1 else 0)
    end
    FillThinParts(votes, crossings, sizes, steps, pause)
    return { Sizes = sizes, Scales = scales, Steps = steps, Cubes = votes }
end

--- Returns the first cube of each block and its size, as 6 numbers for each. Empties the grid.
--- Stops at `max_blocks`, as it's too many then.
local function TakeBlocks(grid: Grid, max_blocks: number, pause: ()->()): ({number}, boolean)
    local cubes, sizes, steps = grid.Cubes, grid.Sizes, grid.Steps
    local blocks = {}

    -- Whether all cubes are there from `first`, `count_u` in one direction and `count_v` in another
    local function IsFull(first: number, count_u: number, step_u: number, count_v: number, step_v: number): boolean
        for _ = 1, count_v do
            local index = first
            for _ = 1, count_u do
                if buffer.readu8(cubes, index) == 0 then return false end
                index += step_u
            end
            first += step_v
        end
        return true
    end

    local index = -1
    for z = 0, sizes[3] - 1 do
        for y = 0, sizes[2] - 1 do
            pause()
            for x = 0, sizes[1] - 1 do
                index += 1
                if buffer.readu8(cubes, index) == 0 then continue end
                if #blocks // 6 >= max_blocks then return blocks, false end

                local start = { x, y, z }
                local best, best_volume = { 1, 1, 1 }, 0
                for _, order in ORDERS do
                    local count = { 1, 1, 1 }
                    for _, axis in order do
                        local u, v = axis % 3 + 1, (axis + 1) % 3 + 1
                        while start[axis] + count[axis] < sizes[axis]
                            and IsFull(index + count[axis] * steps[axis], count[u], steps[u], count[v], steps[v])
                        do
                            count[axis] += 1
                        end
                    end
                    local volume = count[1] * count[2] * count[3]
                    if volume > best_volume then best, best_volume = count, volume end
                end

                for k = 0, best[3] - 1 do
                    for j = 0, best[2] - 1 do
                        buffer.fill(cubes, index + j * steps[2] + k * steps[3], 0, best[1])
                    end
                end
                for _, number in { x, y, z, best[1], best[2], best[3] } do
                    table.insert(blocks, number)
                end
            end
        end
    end
    return blocks, true
end

--- With as many cubes as possible for no more than `max_blocks` blocks. None of them has a side shorter than
--- `smallest`, which is compared to the longest side of the model.
return function(mesh: ReadMesh.Mesh, max_blocks: number, smallest: number, pause: ()->()): {Piece}
    local best: {number}, best_grid: Grid? = {}, nil
    local max_cubes = math.clamp(math.floor(1 / smallest + 1e-6), MIN_CUBES, MAX_CUBES)
    local low, high = MIN_CUBES - 1, max_cubes + 1 -- The answer is between these
    local cubes = math.clamp(math.round(2.2 * math.sqrt(max_blocks)), MIN_CUBES, max_cubes)
    for _ = 1, MAX_TRIES do
        local grid = FillGrid(mesh, cubes, pause)
        local blocks, is_all = TakeBlocks(grid, max_blocks, pause)
        local count = #blocks // 6
        if is_all then
            low = cubes
            if count > 0 then best, best_grid = blocks, grid end
            if count >= max_blocks * CLOSE_ENOUGH then break end
        else
            high = cubes
        end
        if high - low <= 1 then break end
        local guess = if is_all and count > 0 then math.round(cubes * math.sqrt(max_blocks * 0.97 / count)) else (low + high) // 2
        cubes = math.clamp(guess, low + 1, high - 1)
    end

    local pieces: {Piece} = {}
    if not best_grid then return pieces end
    local sizes, scales = best_grid.Sizes, best_grid.Scales
    local half_grid = vector.create(sizes[1], sizes[2], sizes[3]) / 2
    local scale = vector.create(scales[1], scales[2], scales[3])
    for i = 1, #best, 6 do
        local first = vector.create(best[i], best[i + 1], best[i + 2])
        local count = vector.create(best[i + 3], best[i + 4], best[i + 5])
        local size = count / scale
        table.insert(pieces, {
            IsWedge = false,
            Center = (first + count / 2 - half_grid) / scale,
            Up = vector.create(0, 1, 0), Back = vector.create(0, 0, 1),
            Height = size.y, Length = size.z, Width = size.x,
        })
    end
    return pieces
end
