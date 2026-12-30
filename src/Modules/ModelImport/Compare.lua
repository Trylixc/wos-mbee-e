--!native
--!optimize 2
-- Measures how much a set of plates looks like the mesh they were made from
local Pieces = require(script.Parent.Pieces)
local ReadMesh = require(script.Parent.ReadMesh)

type Piece = Pieces.Piece

local SAMPLE_COUNT = 800
local FAR_AWAY = 0.03 -- From this distance on something is simply missing
local WRONG_WAY = 0.5 -- How bad it is if the surface there faces away by 90 degrees, compared to missing

--- Points spread over the whole surface, and which way it faces there
export type Samples = { Points: {vector}, Normals: {vector} }

local Compare = {}

function Compare.GetSamples(mesh: ReadMesh.Mesh): Samples
    local X, Y, Z, corners = mesh.X, mesh.Y, mesh.Z, mesh.Corners
    local crosses, total_area = {}, 0
    for i = 1, #corners, 3 do
        local a, b, c = corners[i], corners[i + 1], corners[i + 2]
        local ux, uy, uz = X[b] - X[a], Y[b] - Y[a], Z[b] - Z[a]
        local vx, vy, vz = X[c] - X[a], Y[c] - Y[a], Z[c] - Z[a]
        local cross = vector.create(uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx)
        table.insert(crosses, cross)
        total_area += vector.magnitude(cross)
    end

    local samples = { Points = {}, Normals = {} }
    local area = 0
    for triangle, cross in crosses do
        area += vector.magnitude(cross)
        while #samples.Points < SAMPLE_COUNT and area >= (#samples.Points + 0.5) / SAMPLE_COUNT * total_area do
            -- Not random, so that the same model always gives the same result
            local along, across = #samples.Points * 0.7548776662 % 1, #samples.Points * 0.5698402910 % 1
            if along + across > 1 then along, across = 1 - along, 1 - across end
            local a, b, c = corners[triangle * 3 - 2], corners[triangle * 3 - 1], corners[triangle * 3]
            local rest = 1 - along - across
            table.insert(samples.Points, vector.create(
                X[a] * rest + X[b] * along + X[c] * across,
                Y[a] * rest + Y[b] * along + Y[c] * across,
                Z[a] * rest + Z[b] * along + Z[c] * across
            ))
            table.insert(samples.Normals, vector.normalize(cross))
        end
    end
    return samples
end

--- How far a point is from a rectangle, or from half of one. All places are seen from its center.
local function GetDistance(up: number, back: number, away: number, half_height: number, half_length: number, is_wedge: boolean): number
    local outside_up = math.max(math.abs(up) - half_height, 0)
    local outside_back = math.max(math.abs(back) - half_length, 0)
    if is_wedge then
        -- The slope goes from the top of the back to the bottom of the front
        local past_slope = (up * half_length - back * half_height) / math.sqrt(half_height ^ 2 + half_length ^ 2)
        if past_slope > outside_up and past_slope > outside_back then
            return math.sqrt(past_slope ^ 2 + away ^ 2)
        end
    end
    return math.sqrt(outside_up ^ 2 + outside_back ^ 2 + away ^ 2)
end

--- From 0, the same, to 1, nothing like it
function Compare.GetDifference(samples: Samples, pieces: {Piece}, pause: ()->()): number
    local centers, reaches = table.create(#pieces), table.create(#pieces)
    for i, piece in pieces do
        centers[i] = piece.Center
        reaches[i] = (math.sqrt(piece.Height ^ 2 + piece.Length ^ 2 + (piece.Width or 0) ^ 2) / 2 + FAR_AWAY) ^ 2
    end

    local total = 0
    for i, point in samples.Points do
        if i % 10 == 0 then pause() end
        local normal = samples.Normals[i]
        local least = 1
        for j, center in centers do
            local offset = point - center
            if vector.dot(offset, offset) > reaches[j] then continue end
            local piece = pieces[j]
            local up, back = vector.dot(offset, piece.Up), vector.dot(offset, piece.Back)
            local half_height, half_length = piece.Height / 2, piece.Length / 2

            local distance, match
            if piece.Outward then
                distance = GetDistance(up, back, vector.dot(offset, piece.Outward), half_height, half_length, piece.IsWedge)
                match = vector.dot(normal, piece.Outward)
            else
                -- The side of the block that faces the same way
                local axis_right = vector.cross(piece.Up, piece.Back)
                local right, half_width = vector.dot(offset, axis_right), (piece.Width :: number) / 2
                local facing_up, facing_back, facing_right = vector.dot(normal, piece.Up), vector.dot(normal, piece.Back), vector.dot(normal, axis_right)
                match = math.max(math.abs(facing_up), math.abs(facing_back), math.abs(facing_right))
                if match == math.abs(facing_up) then
                    distance = GetDistance(right, back, up - half_height * math.sign(facing_up), half_width, half_length, false)
                elseif match == math.abs(facing_back) then
                    distance = GetDistance(up, right, back - half_length * math.sign(facing_back), half_height, half_width, false)
                else
                    distance = GetDistance(up, back, right - half_width * math.sign(facing_right), half_height, half_length, false)
                end
            end
            least = math.min(least, distance / FAR_AWAY + (1 - match) * WRONG_WAY)
        end
        total += least
    end
    return total / #samples.Points
end

return Compare
