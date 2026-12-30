--!strict
-- Turns a 3D model file (.stl or .obj) into pieces that can be made out of parts. WoS can't load custom
-- meshes, so what comes out only looks like the model, more so with more parts.
local Pieces = require(script.Pieces)
local ReadMesh = require(script.ReadMesh)
local Simplify = require(script.Simplify)
local FitPlates = require(script.FitPlates)
local FitBlocks = require(script.FitBlocks)
local Compare = require(script.Compare)

export type Piece = Pieces.Piece
export type Failure = ReadMesh.Failure
export type Style = "Wedges" | "Blocks"

export type ImportedModel = {
    IsZUp: boolean, -- 3D printers have Z going up, and Roblox has Y
    Size: vector, -- The longest side is 1
    -- `smallest_side` is compared to the longest side of the model
    GetPieces: (style: Style, max_parts: number, smallest_side: number, pause: ()->())->{Piece},
}

-- More than this isn't needed for the number of parts that WoS can take, and would only take longer
local MAX_TRIANGLES = 20_000

-- Every level is a little rougher than the one before. The first one that needs few enough parts is used.
-- The tolerance is how far the surface can be off, compared to the longest side of the model.
local LEVEL_COUNT = 24
local FIRST_TOLERANCE = 0.0005
local TOLERANCE_STEP = 1.3
local STEPS_BETWEEN = 6 -- How many are tried between the best level and the one before, which needed too many

-- What's round is simplified, and what's flat is left out if it's small. This is how much of the first there
-- is for the same amount of the second. What's best depends on the model, so all of them are tried.
local STRENGTHS = { 1, 2, 4 }

type Level = { Tolerance: number, Mesh: ReadMesh.Mesh }

--- `pause` is called now and then in everything that takes long. It can raise an error to stop it.
--- If there's no model in the file, it raises an error of the type `Failure`.
return function(file_name: string, contents: string, pause: ()->()): ImportedModel
    local mesh, is_z_up = ReadMesh(file_name, contents, pause)
    if #mesh.Corners // 3 > MAX_TRIANGLES then
        local simplifier = Simplify(mesh, pause)
        simplifier.ReduceTo(MAX_TRIANGLES)
        mesh = simplifier.GetMesh()
    end
    mesh.IsFirm = FitPlates(mesh, pause).IsFirm
    local samples = Compare.GetSamples(mesh)

    local function GetTolerance(level: number): number
        return FIRST_TOLERANCE * TOLERANCE_STEP ^ (level - 1)
    end

    local levels_of: {[number]: {Level}} = {} -- For each strength
    local function GetLevels(strength: number, pause: ()->()): {Level}
        if levels_of[strength] then return levels_of[strength] end
        local levels: {Level} = {}
        local simplifier = Simplify(mesh, pause)
        local current, triangle_count = mesh, simplifier.GetTriangleCount()
        for i = 1, LEVEL_COUNT do
            simplifier.ReduceBy((strength * GetTolerance(i)) ^ 4)
            if simplifier.GetTriangleCount() == 0 then break end
            if simplifier.GetTriangleCount() < triangle_count then
                current, triangle_count = simplifier.GetMesh(), simplifier.GetTriangleCount()
            end
            levels[i] = { Tolerance = GetTolerance(i), Mesh = current }
            pause()
        end
        levels_of[strength] = levels
        return levels
    end

    local plates_of: {[ReadMesh.Mesh]: FitPlates.Plates} = {}
    local function GetPlates(max_parts: number, smallest_side: number, pause: ()->()): {Piece}
        local best: {Piece}, least_difference = {}, math.huge
        local best_strength, best_level = 0, 0

        --- Returns whether it's better than what there was
        local function Try(pieces: {Piece}): boolean
            if #pieces == 0 then return false end
            local difference = Compare.GetDifference(samples, pieces, pause)
            if difference >= least_difference then return false end
            best, least_difference = pieces, difference
            return true
        end

        for _, strength in STRENGTHS do
            local levels = GetLevels(strength, pause)
            local found: {Piece} = {}
            local low, high = 0, #levels + 1
            while high - low > 1 do
                local middle = (low + high) // 2
                local level = levels[middle]
                local plates = plates_of[level.Mesh] or FitPlates(level.Mesh, pause)
                plates_of[level.Mesh] = plates
                local pieces = plates.Cover(level.Tolerance, smallest_side, max_parts, pause)
                if pieces then
                    found, high = pieces, middle
                else
                    low = middle
                end
            end
            if Try(found) then best_strength, best_level = strength, high end
        end

        if best_level > 1 then
            local simplifier = Simplify(mesh, pause)
            for i = 1, STEPS_BETWEEN do
                local tolerance = GetTolerance(best_level - 1 + i / (STEPS_BETWEEN + 1))
                simplifier.ReduceBy((best_strength * tolerance) ^ 4)
                local pieces = FitPlates(simplifier.GetMesh(), pause).Cover(tolerance, smallest_side, max_parts, pause)
                if pieces then
                    Try(pieces)
                    break
                end
            end
        end
        return best
    end

    return {
        IsZUp = is_z_up,
        Size = mesh.Size,
        GetPieces = function(style: Style, max_parts: number, smallest_side: number, pause: ()->()): {Piece}
            if style == "Blocks" then return FitBlocks(mesh, max_parts, smallest_side, pause) end
            return GetPlates(max_parts, smallest_side, pause)
        end,
    }
end
