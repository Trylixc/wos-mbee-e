--!native
--!optimize 2
-- Finds out whether the triangles of a model face inwards. The volume only tells for a model that is closed,
-- and many aren't: buildings often have no underside. So this looks at the model from all six sides: what
-- can be seen from there has to face that way.
local VIEW_SIZE = 64 -- The view from each side is this many points wide and high

--- `places` are the X, Y and Z of the vertices, around the middle of the model, which is 1 long
return function(places: {{number}}, corners: {number}, pause: ()->()): boolean
    local score = 0
    for axis = 1, 3 do
        local W, U, V = places[axis], places[axis % 3 + 1], places[(axis + 1) % 3 + 1]
        local first, last = {}, {} -- For each point, how far away the surface is that's seen from either side
        local first_faces, last_faces = {}, {} -- And whether that faces the end of the axis (1) or the start (-1)

        for i = 1, #corners, 3 do
            if i % 300 == 1 then pause() end
            local a, b, c = corners[i], corners[i + 1], corners[i + 2]
            local au, av = (U[a] + 0.5) * VIEW_SIZE, (V[a] + 0.5) * VIEW_SIZE
            local bu, bv = (U[b] + 0.5) * VIEW_SIZE, (V[b] + 0.5) * VIEW_SIZE
            local cu, cv = (U[c] + 0.5) * VIEW_SIZE, (V[c] + 0.5) * VIEW_SIZE
            local area = (bu - au) * (cv - av) - (bv - av) * (cu - au)
            if area == 0 then continue end
            local faces = if area > 0 then 1 else -1

            for v = math.max(math.ceil(math.min(av, bv, cv) - 0.5), 0), math.min(math.floor(math.max(av, bv, cv) - 0.5), VIEW_SIZE - 1) do
                for u = math.max(math.ceil(math.min(au, bu, cu) - 0.5), 0), math.min(math.floor(math.max(au, bu, cu) - 0.5), VIEW_SIZE - 1) do
                    local share_a = ((bu - u - 0.5) * (cv - v - 0.5) - (bv - v - 0.5) * (cu - u - 0.5)) / area
                    local share_b = ((cu - u - 0.5) * (av - v - 0.5) - (cv - v - 0.5) * (au - u - 0.5)) / area
                    local share_c = 1 - share_a - share_b
                    if share_a < 0 or share_b < 0 or share_c < 0 then continue end
                    local depth = W[a] * share_a + W[b] * share_b + W[c] * share_c
                    local point = v * VIEW_SIZE + u + 1
                    if not first[point] or depth < first[point] then first[point], first_faces[point] = depth, faces end
                    if not last[point] or depth > last[point] then last[point], last_faces[point] = depth, faces end
                end
            end
        end
        for point, faces in last_faces do
            score += faces - first_faces[point]
        end
    end
    return score < 0
end
