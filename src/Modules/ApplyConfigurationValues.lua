local AllParts = require(script.Parent.AllParts)
local AnchorColor = require(script.Parent.AnchorColor)
local ExtractedUtil = require(script.Parent.ExtractedUtil)
local GetEnumNames = require(script.Parent.GetEnumNames)
local PluginSettings = require(script.Parent.PluginSettings)
local ConfigValues_G = require(script.Parent.Parent.ConfigValues_G)

local ComponentAdjustmentFunctions = {
	-- Component called Door
	Door = function(object: BasePart, key: string, value: string|boolean)
		if key ~= "Switch" then return end
		object.Transparency = if value then 0.5 else 0
	end,
}

-- Puts back something that was deleted from a part, from the plugin's own copy of that part
local function RestoreChild(Object: BasePart, class_name: string): any
	local original = AllParts:GetPartsHash()[Object.Name].Instance
	local child = original:FindFirstChildWhichIsA(class_name):Clone()
	child.Parent = Object
	return child
end

local function FindSignGui(Object: BasePart): any?
	for _, child in Object:GetChildren() do
		if child:IsA("SurfaceGui") and child:FindFirstChild("SignLabel") then
			return child
		end
	end
	return nil
end

-- Makes a sign look the way it is configured. It sets everything rather than only what
-- changed, because the gui and decal may have been missing until now.
local function UpdateSign(Object: BasePart)
	local SignGui = FindSignGui(Object) or RestoreChild(Object, "SurfaceGui")
	local SignDecal = Object:FindFirstChildWhichIsA("Decal") :: any or RestoreChild(Object, "Decal")
	local SignLabel = SignGui.SignLabel

	local function GetConfig(name: string): string?
		local config = Object:FindFirstChild(name) :: any
		-- Old model codes can turn text like "123" into a number
		return if config then tostring(config.Value) else nil
	end

	local text = GetConfig("SignText")
	if text then
		local is_image = text:sub(1, 3) == "id:"
		SignGui.Enabled = not is_image
		if is_image then
			SignDecal.Texture = "rbxassetid://" .. text:sub(4):gsub(" ", "")
		else
			SignDecal.Texture = ""
			SignLabel.Text = text
		end
	end

	local color = ExtractedUtil.StringToColor3_1(GetConfig("TextColor"))
	if color then
		SignLabel.TextColor3 = color
	end

	local font = GetConfig("TextFont")
	if font then
		for _, font_name in GetEnumNames(Enum.Font) do
			if font:lower() == font_name:lower() then
				SignLabel.Font = font_name
			end
		end
	end
end

-- Gives a bin the color of the resource it's set to
local function UpdateBinColor(bin: BasePart, resource_name: string)
	if not PluginSettings.Get("ColorBins") then return end

	resource_name = resource_name:lower()
	local current_color = bin.Color:ToHex()
	local has_resource_color = false
	for name, part in AllParts:GetPartsHash() do
		if name:lower() == resource_name then
			bin.Color = part.Instance.Color
			return
		end
		if part.Instance.Color:ToHex() == current_color and ExtractedUtil.IsMaterial(part.Instance) then
			has_resource_color = true
		end
	end

	-- Set to nothing, Any or None. A color that the user painted it stays.
	if has_resource_color then
		bin.Color = AllParts:GetPartsHash().Bin.Instance.Color
	end
end

local ADJUST_OFF_COLOR = Color3.fromRGB(17, 17, 17)
local AdjustmentFunctions = {
	Light = function(Object, Index, Value)
		if Index == "LightRange" then Index = "Range" end
		for _, light in Object:GetChildren() do
			if not light:IsA("Light") then continue end
			pcall(function()
				light[Index] = Value
			end)
		end
	end,

	Polysilicon = function(Object, Index, Value)
		if Index == "PolysiliconMode" then
			if Value == "Activate" then
				Object.Color = Color3.fromRGB(255, 0, 191)
			elseif Value == "Deactivate" then
				Object.Color = Color3.fromRGB(0, 0, 255)
			elseif Value == "FlipFlop" then
				Object.Color = Color3.fromRGB(204, 142, 105)
			end
		end
	end,

	Anchor = function(Object, Index, Value)
		if Index ~= "Anchored" then return end
		AnchorColor.Show(Object, Value)
	end,

	Bin = function(Object, Index, Value)
		if Index ~= "Resource" then return end
		UpdateBinColor(Object, tostring(Value))
	end,

	Valve = function(Object, _, Value)
		Object.Color = if Value then Color3.fromRGB(159, 161, 172) else ADJUST_OFF_COLOR
	end,

	TriggerSwitch = function(Object, _, Value)
		Object.Color = if Value then Color3.fromRGB(91, 154, 76) else ADJUST_OFF_COLOR
	end,

	Switch = function(Object, _, Value)
		Object.Color = if Value then Color3.fromRGB(0, 255, 0) else Color3.fromRGB(17, 17, 17)
	end,

	Hatch = function(Object, _, Value)
		Object.Color = if Value then Color3.fromRGB(163, 162, 165) else ADJUST_OFF_COLOR
	end,

	Apparel = function(Object, Index, Value)
		if Index ~= "Limb" then return end

		if Value == "Torso" then
			Object.Size = Vector3.new(2, 2, 1)
		elseif Value == "Head" then
			Object.Size = Vector3.new(1, 1, 1)
		else
			Object.Size = Vector3.new(1, 2, 1)
		end
	end,

	Prosthetic = function(Object, Index, Value)
		if Index ~= "Limb" then return end

		if Value == "Torso" then
			Object.Size = Vector3.new(2, 2, 1)
		elseif Value == "Head" then
			Object.Size = Vector3.new(2, 1, 1)
		else
			Object.Size = Vector3.new(1, 2, 1)
		end
	end,

	Instrument = function(Object, _, Value)
		local InstrumentGui = Object:FindFirstChildWhichIsA("SurfaceGui")
		InstrumentGui.Default.Type.Text = Value
	end,

	Sign = function(Object, Index, Value)
		if Index == "TextColor" then
			-- It is typed as 0-255, but has to be stored as 0-1
			local Color = ExtractedUtil.StringToColor3_255(Value)
			if Color then
				Object:FindFirstChild("TextColor").Value = ExtractedUtil.Color3ToString_1(Color)
			end
		end
		UpdateSign(Object)
	end,
}

local function GetSameConfigOfOtherObject(otherObject: BasePart, referenceConfig: ValueBase): ValueBase?
	local IS_COMPONENT_CONFIG = assert(referenceConfig.Parent, "Reference config has been destroyed"):IsA("Configuration")
	if IS_COMPONENT_CONFIG then
		local component = otherObject:FindFirstChild(referenceConfig.Parent.Name)
		return if component then component:FindFirstChild(referenceConfig.Name) :: ValueBase? else nil
	else
		return otherObject:FindFirstChild(referenceConfig.Name) :: ValueBase?
	end
end

-- Class name of part, Part instance, Value Instance, New Value
return function(ItemIdentifier: string?, RootObject: BasePart, Value: ValueBase, ValueStatus: any)
	-- Get a list of objects that need to be configured
	local objects: {BasePart}
	if ItemIdentifier then
		objects = ConfigValues_G[ItemIdentifier]
	else
		objects = {RootObject}
	end

	-- Get the AdjustmentFunction for this config
	local AdjustmentFunction = ComponentAdjustmentFunctions[assert(Value.Parent).Name] or AdjustmentFunctions[RootObject.Name]

	-- Configure each object
	for _, object in objects do
		local otherValue = GetSameConfigOfOtherObject(object, Value) :: ConfigValue?
		if not otherValue then continue end
		otherValue.Value = ValueStatus

		-- Run adjustment function if it exists
		if AdjustmentFunction then
			AdjustmentFunction(object, Value.Name, ValueStatus)
		end
	end
end