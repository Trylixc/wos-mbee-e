-- Every material has a largest volume that a part of it can have in WoS. This divides parts that are larger.
local Pieces = require(script.Parent.Pieces)
local Touching = require(script.Parent.Touching)

type PartSpec = Touching.PartSpec

local CutParts = {}

--- How often a block is cut in each direction, for as few parts as possible that are no larger than `max_volume`
local function GetCuts(size: Vector3, max_volume: number): Vector3
    local count = math.ceil(size.X * size.Y * size.Z / max_volume - 1e-6)
    if count <= 1 then return Vector3.one end

    local longest = math.max(size.X, size.Y, size.Z)
    if longest / count >= math.min(size.X, size.Y, size.Z) then
        if longest == size.X then return Vector3.new(count, 1, 1) end
        return if longest == size.Y then Vector3.new(1, count, 1) else Vector3.new(1, 1, count)
    end
    -- Slices would be too thin, so cut it up into blocks
    local x, y, z = 1, 1, 1
    while size.X / x * size.Y / y * size.Z / z > max_volume * (1 + 1e-6) do
        local side_x, side_y, side_z = size.X / x, size.Y / y, size.Z / z
        if side_x >= side_y and side_x >= side_z then
            x += 1
        elseif side_y >= side_z then
            y += 1
        else
            z += 1
        end
    end
    return Vector3.new(x, y, z)
end

--- The volume of a wedge counts as that of the block around it, as it does in the game
local function Count(is_wedge: boolean, size: Vector3, max_volume: number): number
    if size.X * size.Y * size.Z <= max_volume then return 1 end
    if is_wedge then
        local half = Vector3.new(size.X, size.Y / 2, size.Z / 2)
        return Count(false, half, max_volume) + 2 * Count(true, half, max_volume)
    end
    local cuts = GetCuts(size, max_volume)
    return cuts.X * cuts.Y * cuts.Z
end

--- The six walls of a hollow block, which don't overlap. Nil if it's better to leave it solid: when that takes
--- as few parts, or when the walls would leave no room inside.
local function GetWalls(size: Vector3, thickness: number, max_volume: number): {{ Center: Vector3, Size: Vector3 }}?
    if size.X * size.Y * size.Z <= max_volume then return nil end
    if math.min(size.X, size.Y, size.Z) <= thickness * 2 then return nil end

    local walls, count = {}, 0
    local wall_size = size
    for _, axis in { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis } do
        local flat = wall_size - axis * (wall_size:Dot(axis) - thickness)
        for _, side in { -1, 1 } do
            table.insert(walls, { Center = axis * side * (size:Dot(axis) - thickness) / 2, Size = flat })
            count += Count(false, flat, max_volume)
        end
        wall_size -= axis * thickness * 2 -- The next ones go in between
    end
    return if count < Count(false, size, max_volume) then walls else nil
end

--- Adds a part to the list, cut up if it's too large
function CutParts.Add(specs: {PartSpec}, spec: PartSpec, max_volume: number)
    local size, cframe = spec.Size, spec.CFrame
    if size.X * size.Y * size.Z <= max_volume then
        table.insert(specs, spec)
    elseif spec.IsWedge then
        -- A block in the corner, and what is left on both sides of it are wedges again
        local half = Vector3.new(size.X, size.Y / 2, size.Z / 2)
        for _, part in {
            { IsWedge = false, CFrame = cframe * CFrame.new(0, -size.Y / 4, size.Z / 4), Size = half },
            { IsWedge = true, CFrame = cframe * CFrame.new(0, size.Y / 4, size.Z / 4), Size = half },
            { IsWedge = true, CFrame = cframe * CFrame.new(0, -size.Y / 4, -size.Z / 4), Size = half },
        } do
            CutParts.Add(specs, part, max_volume)
        end
    else
        local cuts = GetCuts(size, max_volume)
        local part_size = size / cuts
        for x = 1, cuts.X do
            for y = 1, cuts.Y do
                for z = 1, cuts.Z do
                    table.insert(specs, {
                        IsWedge = false,
                        CFrame = cframe * CFrame.new((Vector3.new(x, y, z) - Vector3.one / 2) * part_size - size / 2),
                        Size = part_size,
                    })
                end
            end
        end
    end
end

--- The same for a block that can also be made hollow, with walls as thick as the plates
function CutParts.AddSolid(specs: {PartSpec}, spec: PartSpec, thickness: number, max_volume: number)
    local walls = GetWalls(spec.Size, thickness, max_volume)
    if not walls then return CutParts.Add(specs, spec, max_volume) end
    for _, wall in walls do
        CutParts.Add(specs, { IsWedge = false, CFrame = spec.CFrame * CFrame.new(wall.Center), Size = wall.Size }, max_volume)
    end
end

--- How large the part for a piece is, for a model with a longest side of `size` studs
function CutParts.GetSize(piece: Pieces.Piece, size: number, thickness: number): Vector3
    return Vector3.new(if piece.Width then piece.Width * size else thickness, piece.Height * size, piece.Length * size)
end

--- How many parts the pieces take, and how many it would be for the plates alone if all of those were as large
--- as they can be. Dividing the surface up into other plates never takes much less than that. For solid pieces
--- there's no such limit, as larger ones can be hollow.
function CutParts.CountAll(pieces: {Pieces.Piece}, size: number, thickness: number, max_volume: number): (number, number)
    local count, plate_volume = 0, 0
    for _, piece in pieces do
        local part_size = CutParts.GetSize(piece, size, thickness)
        local walls = if piece.Width then GetWalls(part_size, thickness, max_volume) else nil
        if walls then
            for _, wall in walls do
                count += Count(false, wall.Size, max_volume)
            end
        else
            count += Count(piece.IsWedge, part_size, max_volume)
        end
        if not piece.Width then
            plate_volume += part_size.X * part_size.Y * part_size.Z / (if piece.IsWedge then 2 else 1)
        end
    end
    return count, plate_volume / max_volume
end

return CutParts
