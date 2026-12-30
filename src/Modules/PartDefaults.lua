-- What parts have when they are placed. The models in the Parts folder have the same values as in
-- the game. This keeps what the user filled in to be different, and gives it to a new part.
local plugin = _G.plugin

local AllParts = require(script.Parent.AllParts)
local ApplyConfigurationValues = require(script.Parent.ApplyConfigurationValues)
local Compilers = require(script.Parent.Compilers)
local ExtractedUtil = require(script.Parent.ExtractedUtil)
local Fusion = require(script.Parent.Parent.Packages.fusion)

local peek = Fusion.peek
local scope = Fusion.scoped(Fusion)

local SAVE_KEY = "PartDefaults"
local SIZE = "Size of part" -- Not just "Size", as the FluidProjector has a setting with that name

export type Row = {
	Part: string,
	Name: string, -- The name of the setting, or `SIZE`
	Label: string,
	Type: string, -- As in PartData
	GameValue: any, -- Text, or a boolean if that's the type
	Options: {string}?,
}

-- What MBEE used to have different from the game, with what it was. The settings show these first.
local USED_TO_DIFFER: {{any}} = {
	{"GravityGenerator", "Gravity", "0.15"},
	{"Pipe", SIZE, "8, 1, 1"},
	{"Chute", SIZE, "8, 1, 1"},
	{"HeatPipe", SIZE, "8, 1, 1"},
	{"Disk", SIZE, "1, 1, 1"},
	{"Tank", SIZE, "4, 4, 4"},
	{"Keyboard", SIZE, "5, 1, 2"},
	{"Button", SIZE, "2, 1, 2"},
	{"WirelessButton", SIZE, "2, 1, 2"},
	{"Polysilicon", SIZE, "2, 1, 1"},
	{"Router", SIZE, "4, 4, 2"},
	{"Light", "Brightness", "1"},
	{"Light", "Shadows"},
	{"Constructor", "Autolock"},
	{"Constructor", "RelativeToConstructor"},
	{"Transformer", "LoopTime", "1"},
	{"Antenna", "AntennaID", "A1"},
	{"Router", "RouterID", "R1"},
	{"Transporter", "TransporterID", "T1"},
}

local PartDefaults = {}

-- saved[part name][row name] = what the user filled in. Only holds what isn't the game's value.
local saved: {[string]: {[string]: any}} = plugin:GetSetting(SAVE_KEY) or {}

-- What a setting has in the game, the way it is written in the Part Configurer
local function GetGameValue(part: BasePart, config_data): any
	local config = part:FindFirstChild(config_data.Name)
	local value: any
	if config and config:IsA("ValueBase") then
		value = (config :: any).Value
	elseif config_data.Type == "Selection" and type(config_data.Options) == "table" then
		value = config_data.Options[(tonumber(config_data.Default) or 0) + 1]
	else
		value = config_data.Default
	end

	if config_data.Type == "boolean" then
		return value == true
	elseif config_data.Type == "Color3" then
		local color = ExtractedUtil.StringToColor3_1(value)
		return if color then ExtractedUtil.Color3ToString_255(color) else ""
	end
	return if value == nil or type(value) == "table" then "" else tostring(value)
end

local function IsResizable(part_name: string): boolean
	local malleability = Compilers:GetSelectedCompiler():GetMalleability(part_name)
	return malleability == nil or type(malleability) == "number"
end

--- Everything that can be filled in for a part
function PartDefaults.GetRows(part_name: string): {Row}
	local rows: {Row} = {}
	if not AllParts:IsValid(part_name) then return rows end
	local part = AllParts:GetPartsHash()[part_name].Instance

	if IsResizable(part_name) then
		table.insert(rows, {
			Part = part_name,
			Name = SIZE,
			Label = `{part_name} Size`,
			Type = "Vector3",
			GameValue = table.concat({part.Size.X, part.Size.Y, part.Size.Z}, ", "),
		})
	end

	local data = AllParts:GetData(part_name)
	for _, config_data in data and data.ConfigData or {} do
		local options = config_data.Options :: any
		table.insert(rows, {
			Part = part_name,
			Name = config_data.Name,
			Label = `{part_name} {config_data.Name}`,
			Type = config_data.Type,
			GameValue = GetGameValue(part, config_data),
			Options = if config_data.Type == "Selection" and type(options) == "table" and type(options[1]) == "string" then options else nil,
		})
	end
	return rows
end

local function FindRow(part_name: string, name: string): Row?
	for _, row in PartDefaults.GetRows(part_name) do
		if row.Name == name then
			return row
		end
	end
	return nil
end

--- What to show when no part is searched for: what MBEE had different, then what else the user filled in
function PartDefaults.GetMainRows(): {Row}
	local rows = {}
	local is_listed = {}
	for _, entry in USED_TO_DIFFER do
		local row = FindRow(entry[1], entry[2])
		if not row then continue end
		row.Options = if entry[3] then {entry[3]} else nil
		is_listed[row.Label] = true
		table.insert(rows, row)
	end

	local others = {}
	for part_name in saved do
		for _, row in PartDefaults.GetRows(part_name) do
			if saved[part_name][row.Name] ~= nil and not is_listed[row.Label] then
				table.insert(others, row)
			end
		end
	end
	table.sort(others, function(a, b)
		return a.Label < b.Label
	end)
	return table.move(others, 1, #others, #rows + 1, rows)
end

local values = {}

--- What is filled in for a row. For text that is "" if it's to be like in the game. Setting it saves it.
function PartDefaults.GetValue(row: Row): Fusion.Value<any>
	local key = `{row.Part}/{row.Name}`
	if not values[key] then
		local like_game = if row.Type == "boolean" then row.GameValue else ""
		local saved_value = saved[row.Part] and saved[row.Part][row.Name]
		local value = scope:Value(if saved_value == nil then like_game else saved_value)
		scope:Observer(value):onChange(function()
			local new = peek(value)
			local changes = saved[row.Part] or {}
			changes[row.Name] = if new == like_game then nil else new
			saved[row.Part] = if next(changes) == nil then nil else changes
			plugin:SetSetting(SAVE_KEY, saved)
		end)
		values[key] = {Value = value, LikeGame = like_game}
	end
	return values[key].Value
end

--- Makes every new part like in the game again
function PartDefaults.Reset()
	for _, entry in values do
		entry.Value:set(entry.LikeGame)
	end
	-- What wasn't on the screen yet
	table.clear(saved)
	plugin:SetSetting(SAVE_KEY, saved)
end

local function SetSize(part: BasePart, text: string)
	local numbers = {}
	for number in text:gmatch("[%d.]+") do
		table.insert(numbers, tonumber(number) or 0)
	end
	if #numbers ~= 3 or math.min(numbers[1], numbers[2], numbers[3]) <= 0 then return end

	local size = Vector3.new(numbers[1], numbers[2], numbers[3])
	local mesh = part:FindFirstChildWhichIsA("SpecialMesh")
	if mesh and mesh.MeshType == Enum.MeshType.FileMesh then
		mesh.Scale *= size / part.Size
	end
	part.Size = size
end

local VALUE_CLASSES = {
	boolean = "BoolValue",
	number = "NumberValue",
}

local function SetConfig(part: BasePart, row: Row, value: any)
	local value_class = VALUE_CLASSES[row.Type] or "StringValue"
	local config = part:FindFirstChild(row.Name) :: any
	if config and config.ClassName ~= value_class then return end
	if row.Type == "number" then
		value = tonumber(value)
	end
	if value == nil then return end

	if not config then
		-- Not every model has all of its settings. The Part Configurer adds them the same way.
		config = Instance.new(value_class)
		config.Name = row.Name
		config.Value = value
		config.Parent = part
	end

	if row.Type == "Color3" then
		local color = ExtractedUtil.StringToColor3_255(value)
		if not color then return end
		ApplyConfigurationValues(nil, part, config, value)
		config.Value = ExtractedUtil.Color3ToString_1(color) -- Typed as 0-255, but stored as 0-1
		return
	end
	ApplyConfigurationValues(nil, part, config, value)
end

--- Gives a new part what the user filled in for it. What isn't a proper value is left out.
function PartDefaults.Apply(part: BasePart)
	local changes = saved[part.Name]
	if not changes then return end
	for _, row in PartDefaults.GetRows(part.Name) do
		local value = changes[row.Name]
		if value == nil then continue end
		if row.Name == SIZE then
			SetSize(part, value)
		else
			SetConfig(part, row, value)
		end
	end
end

return PartDefaults
