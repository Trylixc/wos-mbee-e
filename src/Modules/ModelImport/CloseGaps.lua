--!native
--!optimize 2
-- Small things can end up a little away from what they were attached to, as that got simpler. This moves
-- them back until they touch it.
local Touching = require(script.Parent.Touching)

type PartSpec = Touching.PartSpec
type Shape = Touching.Shape

local OVERLAP = 0.01 -- Studs. How far they go into it
local MAX_STEPS = 12 -- Until they touch. One is enough for most.

--- Changes the CFrames in the list. Nothing is moved further than `max_distance`: what is that far from the
--- rest stays there. Returns how many groups that are.
return function(specs: {PartSpec}, max_distance: number, pause: ()->()): number
    local shapes: {Shape} = table.create(#specs)
    for i, spec in specs do
        shapes[i] = Touching.GetShape(spec)
    end
    local groups = Touching.NewGroups(#specs)
    for _, pair in Touching.FindPairs(shapes, pause) do
        groups.Join(pair[1], pair[2])
    end
    local held, loose = groups.GetMembers()

    -- For each loose group, what is the closest to it of all that is held already
    type Loose = { Members: {number}, From: number, To: number, Gap: number }
    local waiting: {Loose} = {}
    for _, members in loose do
        table.insert(waiting, { Members = members, From = 0, To = 0, Gap = math.huge })
    end
    local function LookFor(group: Loose, new: {number})
        for _, from in group.Members do
            pause()
            for _, to in new do
                if Touching.GetBoxGap(shapes[from], shapes[to]) >= group.Gap then continue end
                local gap = Touching.GetGap(shapes[from], shapes[to]) or 0
                if gap < group.Gap then
                    group.From, group.To, group.Gap = from, to, gap
                end
            end
        end
    end
    for _, group in waiting do LookFor(group, held) end

    local floating = 0
    while #waiting > 0 do
        -- The closest one first, as others may be attached to it
        local closest = 1
        for i, group in waiting do
            if group.Gap < waiting[closest].Gap then closest = i end
        end
        local group = table.remove(waiting, closest) :: Loose
        if group.Gap > max_distance then return floating + #waiting + 1 end

        local shape, target = shapes[group.From], shapes[group.To]
        local start = shape.Center
        for _ = 1, MAX_STEPS do
            local gap, direction = Touching.GetGap(shape, target)
            if not gap then break end
            Touching.Move(shape, (direction :: Vector3) * ((gap :: number) + OVERLAP))
        end
        local by = shape.Center - start
        Touching.Move(shape, -by)
        if by.Magnitude <= max_distance * 1.5 then
            for _, index in group.Members do
                Touching.Move(shapes[index], by)
                specs[index].CFrame += by
            end
            for _, other in waiting do LookFor(other, group.Members) end
        else
            floating += 1
        end
    end
    return floating
end
