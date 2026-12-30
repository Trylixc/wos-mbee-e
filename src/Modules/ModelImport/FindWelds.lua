--!native
--!optimize 2
-- Decides which parts get welded to which, so that the model stays in one piece in the game
local Touching = require(script.Parent.Touching)

local MAX_WELDS = 4 -- For each part, besides those needed to keep everything together

--- Returns pairs of indexes in the list
return function(specs: {Touching.PartSpec}, pause: ()->()): {{number}}
    local shapes: {Touching.Shape} = table.create(#specs)
    for i, spec in specs do
        shapes[i] = Touching.GetShape(spec)
    end
    pause()

    local groups = Touching.NewGroups(#specs)
    local welds: {{number}} = {}
    local weld_count = table.create(#specs, 0)
    local function AddWeld(a: number, b: number)
        table.insert(welds, { a, b })
        weld_count[a] += 1
        weld_count[b] += 1
        groups.Join(a, b)
    end

    local others = {}
    for _, pair in Touching.FindPairs(shapes, pause) do
        if groups.GetGroup(pair[1]) ~= groups.GetGroup(pair[2]) then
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
    local held, loose = groups.GetMembers()
    for _, members in loose do
        local best_a, best_b, least = nil, nil, math.huge
        for _, a in members do
            pause()
            for _, b in held do
                local gap = Touching.GetBoxGap(shapes[a], shapes[b])
                if gap < least then best_a, best_b, least = a, b, gap end
            end
        end
        if best_a and best_b then AddWeld(best_a, best_b) end
    end
    return welds
end
