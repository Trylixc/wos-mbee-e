-- The checks on the selected parts. Each puts a colored box around the parts that have a problem.
local Compilers = require(script.Parent.Compilers)
local CreateThrottled = require(script.Parent.CreateThrottled)
local ExtractedUtil = require(script.Parent.ExtractedUtil)
local FindDuplicates = require(script.Parent.FindDuplicates)
local InfoConstants = require(script.Parent.Settings)
local PluginSettings = require(script.Parent.PluginSettings)
local Fusion = require(script.Parent.Parent.Packages.fusion)
local THEME = require(script.Parent.Parent.Theme)

local peek = Fusion.peek
local scope = Fusion.scoped(Fusion)

-- While parts are being moved
local MIN_REST = 0.1 -- Seconds between checks
local REST_FACTOR = 5 -- How many times as long as the checks took they rest, so they take a sixth of the time at most
local OVERLAP_SHARE = 0.9 -- How much of its size a part is checked with, so that touching isn't overlapping

type Check = {
	Setting: Fusion.Value<boolean>,
	Color: Fusion.Value<Color3>,
	BoxName: string,
	Boxes: {[BasePart]: SelectionBox},
	-- Returns the parts that have the problem
	Find: (parts: {BasePart})->{BasePart},
}

local SelectionChecks = {}

--- The extra copies of parts in the selection
SelectionChecks.Duplicates = scope:Value({} :: {BasePart})

local function FindTooLarge(parts: {BasePart}): {BasePart}
	local compiler = Compilers:GetSelectedCompiler()
	local found = {}
	for _, part in parts do
		local malleability = compiler:GetMalleability(part.Name)
		if malleability and not ExtractedUtil.CheckMalleabilityValue(part, malleability) then
			table.insert(found, part)
		end
	end
	return found
end

local function FindOverlapping(parts: {BasePart}): {BasePart}
	local found = {}
	for _, part in parts do
		-- Anything can be inside of plain materials, so those never get a warning
		if not InfoConstants.Uncompressable[part.Name] then continue end

		for _, other in workspace:GetPartBoundsInBox(part.CFrame, part.Size * OVERLAP_SHARE) do
			if other ~= part and InfoConstants.Uncompressable[other.Name] then
				table.insert(found, part)
				break
			end
		end
	end
	return found
end

local CHECKS: {Check} = {
	{
		Setting = PluginSettings.Values.MalleabilityToggle,
		Color = THEME.COLORS.MalleabilityCheck,
		BoxName = "MBox",
		Boxes = {},
		Find = FindTooLarge,
	},
	{
		Setting = PluginSettings.Values.OverlapToggle,
		Color = THEME.COLORS.OverlapCheck,
		BoxName = "OBox",
		Boxes = {},
		Find = FindOverlapping,
	},
	{
		Setting = PluginSettings.Values.DuplicateToggle,
		Color = THEME.COLORS.DuplicateCheck,
		BoxName = "DBox",
		Boxes = {},
		Find = function(parts: {BasePart}): {BasePart}
			local duplicates = FindDuplicates(parts)
			SelectionChecks.Duplicates:set(duplicates)
			return duplicates
		end,
	},
}

local function ColorBox(box: SelectionBox, color: Color3)
	box.Color3 = color
	box.SurfaceColor3 = color
end

-- Puts the boxes of a check around these parts. Boxes that are already right stay as they are.
local function ShowBoxes(check: Check, parts: {BasePart})
	local has_problem = {}
	for _, part in parts do
		has_problem[part] = true
		if check.Boxes[part] then continue end

		local box = Instance.new("SelectionBox")
		box.Adornee = part
		ColorBox(box, peek(check.Color))
		box.SurfaceTransparency = 0.8
		box.LineThickness = 0.07
		box.Name = check.BoxName
		box.Archivable = false
		box.Parent = part
		check.Boxes[part] = box
	end

	for part, box in check.Boxes do
		if has_problem[part] then continue end
		box:Destroy()
		check.Boxes[part] = nil
	end
end

local watched_parts: {BasePart} = {}
local connections: {RBXScriptConnection} = {}

local function RunChecks()
	for _, check in CHECKS do
		ShowBoxes(check, if peek(check.Setting) then check.Find(watched_parts) else {})
	end
	if not peek(PluginSettings.Values.DuplicateToggle) then
		SelectionChecks.Duplicates:set({})
	end
end

-- Moving a model changes all of its parts at once. That should be one round of checks, not one for each part.
local ScheduleChecks = CreateThrottled(MIN_REST, REST_FACTOR, RunChecks)

--- Checks these parts now, and again whenever one of them is moved or resized
function SelectionChecks.Watch(parts: {BasePart})
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)

	watched_parts = parts
	for _, part in parts do
		table.insert(connections, part:GetPropertyChangedSignal("Size"):Connect(ScheduleChecks))
		table.insert(connections, part:GetPropertyChangedSignal("CFrame"):Connect(ScheduleChecks))
	end

	RunChecks()
end

for _, check in CHECKS do
	scope:Observer(check.Setting):onChange(RunChecks)
	scope:Observer(check.Color):onChange(function()
		for _, box in check.Boxes do
			ColorBox(box, peek(check.Color))
		end
	end)
end

return SelectionChecks
