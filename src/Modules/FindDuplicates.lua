-- Finds parts that were duplicated and left in the place of the original. The game can't load a
-- model with those in it.
local Compilers = require(script.Parent.Compilers)

local MAX_DISTANCE = 0.01 -- Studs, for the position and for the size
local SPOT_SIZE = 0.1 -- Studs. Only parts in the same spot are compared.
local SPOT_OFFSET = 0.0137 -- Keeps the edges of the spots away from round positions, where most parts are
local MIN_DIRECTION_MATCH = 0.9999 -- Of two directions, where 1 is exactly the same

local function GetSpot(position: Vector3): string
	return string.format(
		"%d %d %d",
		(position.X + SPOT_OFFSET) // SPOT_SIZE,
		(position.Y + SPOT_OFFSET) // SPOT_SIZE,
		(position.Z + SPOT_OFFSET) // SPOT_SIZE
	)
end

local function IsSame(a: BasePart, b: BasePart): boolean
	if a.Name ~= b.Name then return false end
	if (a.Position - b.Position).Magnitude > MAX_DISTANCE then return false end
	if (a.Size - b.Size).Magnitude > MAX_DISTANCE then return false end

	-- Two bars that cross each other are in the same place too, and so are two wedges that form a block
	if a.CFrame.LookVector:Dot(b.CFrame.LookVector) < MIN_DIRECTION_MATCH then return false end
	if a.CFrame.UpVector:Dot(b.CFrame.UpVector) < MIN_DIRECTION_MATCH then return false end

	local metadata = Compilers:GetPartMetadata()
	return metadata:GetShape(a) == metadata:GetShape(b)
end

--- Returns every part that is a copy of one earlier in the list. The part in the list that is copied isn't
--- included, so nothing is missing from the model once the returned ones are deleted.
return function(parts: {BasePart}): {BasePart}
	local duplicates = {}

	-- Comparing every part to every other one would take far too long
	local parts_at: {[string]: {BasePart}} = {}
	for _, part in parts do
		local spot = GetSpot(part.Position)
		local others = parts_at[spot]
		if not others then
			parts_at[spot] = {part}
			continue
		end

		local is_duplicate = false
		for _, other in others do
			if IsSame(part, other) then
				is_duplicate = true
				break
			end
		end
		table.insert(if is_duplicate then duplicates else others, part)
	end

	return duplicates
end
