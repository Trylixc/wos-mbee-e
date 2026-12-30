--!native
--!optimize 2
-- Decides which parts get welded to which, so that the model stays in one piece in the game
local GetPartSpecs = require(script.Parent.GetPartSpecs)

type PartSpec = GetPartSpecs.PartSpec

local MAX_GAP = 0.05 -- Studs, between two parts that count as touching
local MAX_WELDS = 4 -- For each part, besides those needed to keep everything together

type Box = {
    Center: Vector3,
    Axes: {Vector3},
    Half: {number}, -- How far it goes along each of those
    Low: Vector3,
    High: Vector3,
    Index: number,
}

--- Whether two boxes touch: if they don't, then there's a direction to look from in which there is a gap
local function IsTouching(a: Box, b: Box): boolean
    local offset = b.Center - a.Center
    local function HasGap(direction: Vector3): boolean
        local reach = 0
        for i = 1, 3 do
            reach += math.abs(a.Axes[i]:Dot(direction)) * a.Half[i] + math.abs(b.Axes[i]:Dot(direction)) * b.Half[i]
        end
        return math.abs(offset:Dot(direction)) > reach + MAX_GAP
    end
    for i = 1, 3 do
        if HasGap(a.Axes[i]) or HasGap(b.Axes[i]) then return false end
    end
    for i = 1, 3 do
        for j = 1, 3 do
            local direction = a.Axes[i]:Cross(b.Axes[j])
            local length = direction.Magnitude
            if length > 1e-3 and HasGap(direction / length) then return false end
        end
    end
    return true
end

--- Returns pairs of indexes in the list
return function(specs: {PartSpec}, pause: ()->()): {{number}}
    local boxes: {Box} = table.create(#specs)
    for i, spec in specs do
        local cframe, half = spec.CFrame, spec.Size / 2
        local right, up, back = cframe.RightVector, cframe.UpVector, -cframe.LookVector
        local reach = Vector3.new(
            math.abs(right.X) * half.X + math.abs(up.X) * half.Y + math.abs(back.X) * half.Z,
            math.abs(right.Y) * half.X + math.abs(up.Y) * half.Y + math.abs(back.Y) * half.Z,
            math.abs(right.Z) * half.X + math.abs(up.Z) * half.Y + math.abs(back.Z) * half.Z
        )
        boxes[i] = {
            Center = cframe.Position,
            Axes = { right, up, back },
            Half = { half.X, half.Y, half.Z },
            Low = cframe.Position - reach,
            High = cframe.Position + reach,
            Index = i,
        }
    end
    pause()

    -- Only parts that reach the same height are compared
    local sorted = table.clone(boxes)
    table.sort(sorted, function(a, b)
        return if a.Low.Y == b.Low.Y then a.Index < b.Index else a.Low.Y < b.Low.Y
    end)
    local touching: {{number}} = {}
    local open: {Box} = {}
    for _, box in sorted do
        pause()
        local still_open = {}
        for _, other in open do
            if other.High.Y + MAX_GAP < box.Low.Y then continue end
            table.insert(still_open, other)
            if other.Low.X <= box.High.X + MAX_GAP and box.Low.X <= other.High.X + MAX_GAP
                and other.Low.Z <= box.High.Z + MAX_GAP and box.Low.Z <= other.High.Z + MAX_GAP
                and IsTouching(box, other)
            then
                table.insert(touching, { box.Index, other.Index })
            end
        end
        table.insert(still_open, box)
        open = still_open
    end

    -- Parts that are held together belong to the same group, which is known by one of them
    local group_of = table.create(#specs)
    for i = 1, #specs do
        group_of[i] = i
    end
    local function GetGroup(index: number): number
        while group_of[index] ~= index do
            group_of[index] = group_of[group_of[index]]
            index = group_of[index]
        end
        return index
    end

    local welds = {}
    local weld_count = table.create(#specs, 0)
    local function AddWeld(a: number, b: number)
        table.insert(welds, { a, b })
        weld_count[a] += 1
        weld_count[b] += 1
        group_of[GetGroup(a)] = GetGroup(b)
    end

    local others = {}
    for _, pair in touching do
        if GetGroup(pair[1]) ~= GetGroup(pair[2]) then
            AddWeld(pair[1], pair[2])
        else
            table.insert(others, pair)
        end
    end
    -- Some more, or losing one part could make half of it fall off
    for _, pair in others do
        if weld_count[pair[1]] < MAX_WELDS and weld_count[pair[2]] < MAX_WELDS then
            AddWeld(pair[1], pair[2])
        end
    end

    -- What doesn't touch the rest is welded to the part of the largest group that is closest to it
    local members: {[number]: {number}} = {}
    local main_group = 0
    for i = 1, #specs do
        local group = GetGroup(i)
        members[group] = members[group] or {}
        table.insert(members[group], i)
        if main_group == 0 or #members[group] > #members[main_group] then main_group = group end
    end
    local main_members = members[main_group]
    for i = 1, #specs do
        if GetGroup(i) ~= i or i == main_group then continue end -- Once for each group
        local loose = members[i]
        if not loose then continue end -- It's part of another one by now
        local best_a, best_b, least = nil, nil, math.huge
        for _, a in loose do
            pause()
            local box = boxes[a]
            for _, b in main_members do
                local other = boxes[b]
                local gap = Vector3.zero:Max(box.Low - other.High):Max(other.Low - box.High).Magnitude
                if gap < least then best_a, best_b, least = a, b, gap end
            end
        end
        if best_a and best_b then AddWeld(best_a, best_b) end
    end
    return welds
end
