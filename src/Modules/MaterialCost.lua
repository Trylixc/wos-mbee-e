--[[
	Works out what the selected parts cost to build, and opens the list in a script tab.

	It opens a tab instead of printing because the Output window is often closed,
	which made the button look like it did nothing.
]]

local HttpService = game:GetService("HttpService")

local AllParts = require(script.Parent.AllParts)
local CreateOutputScript = require(script.Parent.CreateOutputScript)
local ExtractedUtil = require(script.Parent.ExtractedUtil)
local PluginSettings = require(script.Parent.PluginSettings)
local WosSelection = require(script.Parent.WosSelection)

local OUTPUT_SCRIPT_NAME = "MBEEEMaterials"

-- How many there are of each part, by part name
type Counts = {[string]: number}

local function Add(counts: Counts, part_name: string, amount: number)
	counts[part_name] = (counts[part_name] or 0) + amount
end

-- Gets the recipe for a part, or nil if it can't be crafted ingame
local function GetRecipe(part_name: string): Counts?
	local part_data = AllParts:GetData(part_name)
	if part_data == nil or part_data.Craftable == false then
		return nil
	end
	return part_data.Recipe
end

-- Raw materials are found in the universe rather than crafted, so they cost themselves
local function IsRawMaterial(part_name: string): boolean
	local part_data = AllParts:GetData(part_name)
	if part_data then
		return part_data.ClassType == "Natural"
	end
	-- Materials the user added themselves have no part data
	return AllParts:IsValid(part_name) and AllParts:IsCustom(part_name)
end

-- Adds the cost of `amount` of a part, following recipes down to raw materials.
-- Parts that are neither craftable nor raw materials end up in `not_included`.
local function AddCost(part_name: string, amount: number, raw_materials: Counts, not_included: Counts)
	local recipe = GetRecipe(part_name)
	if recipe then
		for ingredient, amount_each in recipe do
			AddCost(ingredient, amount_each * amount, raw_materials, not_included)
		end
	elseif IsRawMaterial(part_name) then
		Add(raw_materials, part_name, amount)
	else
		Add(not_included, part_name, amount)
	end
end

-- Lists part names with the largest amount first
local function SortedNames(counts: Counts): {string}
	local names = {}
	for part_name in counts do
		table.insert(names, part_name)
	end
	table.sort(names, function(a, b)
		if counts[a] == counts[b] then
			return a < b
		end
		return counts[a] > counts[b]
	end)
	return names
end

-- Writes one line for each part, and joins them with `separator`
local function FormatLines(counts: Counts, separator: string, format_line: (part_name: string, amount: number) -> string): string
	local lines = {}
	for _, part_name in SortedNames(counts) do
		table.insert(lines, format_line(part_name, counts[part_name]))
	end
	return table.concat(lines, separator)
end

local function FormatPretty(part_count: number, raw_materials: Counts, all_parts: Counts, not_included: Counts): string
	local function Section(title: string, counts: Counts): string
		if next(counts) == nil then
			return `{title}\n    (none)`
		end
		return `{title}\n` .. FormatLines(counts, "\n", function(part_name, amount)
			return `    {amount}x {part_name}`
		end)
	end

	local sections = {
		`Material cost of {part_count} selected part{if part_count == 1 then "" else "s"}`,
		Section("Raw Materials:", raw_materials),
	}
	if next(not_included) then
		table.insert(sections, Section("Not in the cost above, as they can't be crafted:", not_included))
	end
	table.insert(sections, Section("All Parts:", all_parts))

	-- As a comment, so the script editor doesn't underline all of it as errors
	return "--[==[\n" .. table.concat(sections, "\n\n") .. "\n]==]"
end

local function FormatLua(raw_materials: Counts, all_parts: Counts, not_included: Counts): string
	local function Section(key: string, counts: Counts): string
		return `\t{key} = \{\n` .. FormatLines(counts, "", function(part_name, amount)
			return string.format("\t\t[%q] = %d,\n", part_name, amount)
		end) .. "\t},\n"
	end
	return "return {\n"
		.. Section("RawMaterials", raw_materials)
		.. Section("NotIncluded", not_included)
		.. Section("AllParts", all_parts)
		.. "}"
end

local function FormatJson(raw_materials: Counts, all_parts: Counts, not_included: Counts): string
	local function Section(key: string, counts: Counts): string
		return `\t"{key}": \{\n` .. FormatLines(counts, ",\n", function(part_name, amount)
			return `\t\t{HttpService:JSONEncode(part_name)}: {amount}`
		end) .. "\n\t}"
	end
	return "{\n" .. table.concat({
		Section("RawMaterials", raw_materials),
		Section("NotIncluded", not_included),
		Section("AllParts", all_parts),
	}, ",\n") .. "\n}"
end

-- Returns nil when the list was opened, or else a few words on why it wasn't
return function(): string?
	local selected_parts = WosSelection()
	if #selected_parts == 0 then
		return "No WoS parts selected"
	end

	local success = ExtractedUtil.HistoricEvent("MaterialCost", "Get Material Cost", function()
		local all_parts: Counts = {}
		for _, part in selected_parts do
			Add(all_parts, part.Name, 1)
		end

		local raw_materials: Counts = {}
		local not_included: Counts = {}
		for part_name, amount in all_parts do
			AddCost(part_name, amount, raw_materials, not_included)
		end

		local output_mode = PluginSettings.Get("GetRequiredMaterialsForSelectionOutputMode"):lower()
		local text
		if output_mode == "lua" then
			text = FormatLua(raw_materials, all_parts, not_included)
		elseif output_mode == "json" then
			text = FormatJson(raw_materials, all_parts, not_included)
		else
			text = FormatPretty(#selected_parts, raw_materials, all_parts, not_included)
		end

		-- Only keep the latest list
		local old_output = workspace:FindFirstChild(OUTPUT_SCRIPT_NAME)
		if old_output and old_output:IsA("Script") then
			old_output:Destroy()
		end

		local output_script = CreateOutputScript(text, OUTPUT_SCRIPT_NAME, true)
		if output_script then
			-- It's only a list, so it shouldn't run when the place is playtested
			output_script.Enabled = false
		end
	end)

	if not success then
		return "Failed, see Output window"
	end
	return nil
end
