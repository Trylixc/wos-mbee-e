-- Turns pieces into the exact place and size of parts
local CloseGaps = require(script.Parent.CloseGaps)
local Pieces = require(script.Parent.Pieces)
local Touching = require(script.Parent.Touching)

type Piece = Pieces.Piece

export type PartSpec = Touching.PartSpec

local SAME_DISTANCE = 0.02 -- Studs. Closer together than this counts as the same place.
local MAX_MOVE = 0.03 -- How far something loose is moved to the rest at most, compared to the longest side

local function ToVector3(v: vector): Vector3
    return Vector3.new(v.x, v.y, v.z)
end

--- Cuts a part until none of it has more volume than `max_volume`. The volume of a wedge counts as that of
--- the block around it, as it does in the game.
local function AddInParts(specs: {PartSpec}, spec: PartSpec, max_volume: number)
    local size, cframe = spec.Size, spec.CFrame
    local volume = size.X * size.Y * size.Z
    if volume <= max_volume then
        table.insert(specs, spec)
    elseif spec.IsWedge then
        -- A block in the corner, and what is left on both sides of it are wedges again
        local half = Vector3.new(size.X, size.Y / 2, size.Z / 2)
        for _, part in {
            { IsWedge = false, CFrame = cframe * CFrame.new(0, -size.Y / 4, size.Z / 4), Size = half },
            { IsWedge = true, CFrame = cframe * CFrame.new(0, size.Y / 4, size.Z / 4), Size = half },
            { IsWedge = true, CFrame = cframe * CFrame.new(0, -size.Y / 4, -size.Z / 4), Size = half },
        } do
            AddInParts(specs, part, max_volume)
        end
    else
        local count = math.ceil(volume / max_volume - 1e-6)
        local longest = math.max(size.X, size.Y, size.Z)
        local direction = if longest == size.X then Vector3.xAxis elseif longest == size.Y then Vector3.yAxis else Vector3.zAxis
        for i = 1, count do
            table.insert(specs, {
                IsWedge = false,
                CFrame = cframe * CFrame.new(direction * longest * ((i - 0.5) / count - 0.5)),
                Size = size - direction * longest * (1 - 1 / count),
            })
        end
    end
end

--- Without parts that take up exactly the same place as another one, as the game can't load those. Both
--- sides of something thin can end up like that.
local function RemoveDuplicates(specs: {PartSpec}): {PartSpec}
    -- What the place and shape of a part come down to: its middle, how far it reaches, and for a wedge also
    -- which way the heavy side is
    local infos = table.create(#specs)
    for i, spec in specs do
        local cframe, size = spec.CFrame, spec.Size
        local right, up, back = cframe.RightVector * size.X, cframe.UpVector * size.Y, -cframe.LookVector * size.Z
        infos[i] = {
            Spec = spec,
            Index = i,
            Position = cframe.Position,
            Reach = Vector3.new(
                math.abs(right.X) + math.abs(up.X) + math.abs(back.X),
                math.abs(right.Y) + math.abs(up.Y) + math.abs(back.Y),
                math.abs(right.Z) + math.abs(up.Z) + math.abs(back.Z)
            ),
            Heavy = if spec.IsWedge then (back - up) / 6 else Vector3.zero,
        }
    end
    table.sort(infos, function(a, b)
        return if a.Position.X == b.Position.X then a.Index < b.Index else a.Position.X < b.Position.X
    end)

    local is_duplicate: {[PartSpec]: boolean} = {}
    for i, info in infos do
        for j = i - 1, 1, -1 do
            local other = infos[j]
            if info.Position.X - other.Position.X > SAME_DISTANCE then break end
            if not is_duplicate[other.Spec]
                and info.Spec.IsWedge == other.Spec.IsWedge
                and (info.Position - other.Position).Magnitude <= SAME_DISTANCE
                and (info.Reach - other.Reach).Magnitude <= SAME_DISTANCE * 2
                and (info.Heavy - other.Heavy).Magnitude <= SAME_DISTANCE
            then
                is_duplicate[info.Spec] = true
                break
            end
        end
    end
    local kept = {}
    for _, spec in specs do
        if not is_duplicate[spec] then table.insert(kept, spec) end
    end
    return kept
end

--- `size` is how long the longest side of the model becomes, and `thickness` is that of the plates, in studs.
--- Also returns how many groups of parts don't touch the rest.
return function(
    pieces: {Piece},
    rotation: CFrame,
    size: number,
    thickness: number,
    max_volume: number,
    pause: ()->()
): ({PartSpec}, number)
    local specs: {PartSpec} = {}
    for _, piece in pieces do
        local center = ToVector3(piece.Center) * size
        local width = if piece.Width then piece.Width * size else thickness
        if piece.Outward then
            center -= ToVector3(piece.Outward) * width / 2
        end
        local up, back = ToVector3(piece.Up), ToVector3(piece.Back)
        AddInParts(specs, {
            IsWedge = piece.IsWedge,
            CFrame = rotation * CFrame.fromMatrix(center, up:Cross(back), up, back),
            Size = Vector3.new(width, piece.Height * size, piece.Length * size),
        }, max_volume)
    end
    local floating = CloseGaps(specs, size * MAX_MOVE, pause)
    return RemoveDuplicates(specs), floating
end
