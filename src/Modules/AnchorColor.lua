-- Shows an active anchor in red, and remembers the color it really has.
-- The game paints an active anchor red by itself. If the red were compiled, the game would take it
-- for the anchor's own color, and the anchor would stay red when it is turned off.
local AllParts = require(script.Parent.AllParts)

local ACTIVE_COLOR = Color3.fromRGB(255, 0, 0)
local REAL_COLOR_ATTRIBUTE = "MBEEE_AnchorColor"

local AnchorColor = {}

local function IsRed(anchor: BasePart): boolean
	return anchor.Color:ToHex() == ACTIVE_COLOR:ToHex()
end

-- What color a red anchor has when it's off
local function GetRealColor(anchor: BasePart): Color3
	-- Anchors from before this was remembered are taken to have the normal color
	return anchor:GetAttribute(REAL_COLOR_ATTRIBUTE) or AllParts:GetPartsHash().Anchor.Instance.Color
end

function AnchorColor.Show(anchor: BasePart, is_active: boolean)
	if is_active then
		if IsRed(anchor) then return end
		anchor:SetAttribute(REAL_COLOR_ATTRIBUTE, anchor.Color)
		anchor.Color = ACTIVE_COLOR
	else
		-- Not red means that it was painted while it was active, so leave that
		if IsRed(anchor) then
			anchor.Color = GetRealColor(anchor)
		end
		anchor:SetAttribute(REAL_COLOR_ATTRIBUTE, nil)
	end
end

-- Whether the anchor's setting for being active is on
function AnchorColor.IsActive(anchor: BasePart): boolean
	local setting = anchor:FindFirstChild("Anchored")
	return setting ~= nil and setting:IsA("BoolValue") and setting.Value
end

--- Gives the active anchors in the list their real color. Call the function it returns to make them red again.
function AnchorColor.UseRealColors(parts: {BasePart}): ()->()
	local changed = {}
	for _, part in parts do
		if part.Name == "Anchor" and IsRed(part) and AnchorColor.IsActive(part) then
			table.insert(changed, part)
			part.Color = GetRealColor(part)
		end
	end
	return function()
		for _, anchor in changed do
			anchor.Color = ACTIVE_COLOR
		end
	end
end

return AnchorColor
