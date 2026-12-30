local plugin = _G.plugin

local ExtractedUtil = require(script.Parent.Modules.ExtractedUtil)
local Fusion = require(script.Parent.Packages.fusion)
local scoped = Fusion.scoped

local function CSplat(v: number): Color3
    return Color3.fromRGB(v, v, v)
end

-- I actually despise whoever did this instead of storing it as HEX
local function StringToColor3(str: string): Color3?
	if not str then return end
	local newStr = string.gsub(str, "%s", "")
	local Vals = string.split(newStr, ",")
	return if #Vals >= 3 then Color3.fromRGB(unpack(Vals :: any)) else nil
end

-- The "Cockpit" look. Each of these can be changed in the advanced settings.
local DEFAULTS = {
    MainBackground = Color3.fromRGB(13, 28, 51), -- At the bottom of a window, it gets darker upwards
    MainText = Color3.fromRGB(207, 228, 251),
    DimmedText = Color3.fromRGB(134, 165, 199),
    ScrollBarBackground = Color3.fromRGB(10, 21, 38),
    ScrollBar = Color3.fromRGB(70, 112, 160),
    InputFieldBackground = Color3.fromRGB(10, 21, 38),
    Border = Color3.fromRGB(43, 74, 112),
    ButtonHover = Color3.fromRGB(30, 60, 98),
    Button = Color3.fromRGB(18, 38, 64),
    ButtonText = Color3.fromRGB(5, 10, 20), -- On buttons filled with the accent color
    MainButton = Color3.fromRGB(150, 200, 255), -- A button that is being pressed
    MainContrast = Color3.fromRGB(150, 200, 255), -- The accent color
    MalleabilityCheck = Color3.fromRGB(255, 0, 0),
    OverlapCheck = Color3.fromRGB(255, 255, 0),
    DuplicateCheck = Color3.fromRGB(255, 0, 255),
}

-- Colors are saved per look, so ones picked for an older look don't end up in this one
local SETTING_PREFIX = "Cockpit"

local THEMES = {}

do -- The defaults
    THEMES.Cockpit = {}
end

do -- Purple high contrast theme
    local PURPLE = Color3.fromRGB(128, 0, 255)
    THEMES.HighContrast = {
        MainBackground = CSplat(0),
        MainText = PURPLE,
        DimmedText = CSplat(128),
        ScrollBarBackground = CSplat(0),
        ScrollBar = PURPLE,
        InputFieldBackground = CSplat(16),
        Border = PURPLE,
        -- ButtonHover = Enum.StudioStyleGuideColor.Button,
        -- Button = Enum.StudioStyleGuideColor.MainBackground,
        ButtonText = CSplat(255),
        -- MainButton = Enum.StudioStyleGuideColor.MainButton,
        MainContrast = PURPLE,
        MalleabilityCheck = Color3.fromRGB(255, 0, 0),
        OverlapCheck = Color3.fromRGB(255, 255, 0),
    }
end

local scope = scoped(Fusion)

local Theme = {}

-- Sizes in pixels. The height of a text is that of its whole line.
Theme.ROW_HEIGHT = 28
Theme.BUTTON_HEIGHT = 32
Theme.SMALL_BUTTON_HEIGHT = 23
Theme.HEADER_HEIGHT = 22
Theme.LINKS_HEIGHT = 16
Theme.LIST_PADDING = 9 -- Between the controls in a window
Theme.WINDOW_PADDING_X = 14
Theme.WINDOW_PADDING_Y = 8
Theme.TEXT_SIZE = 17
Theme.BUTTON_TEXT_SIZE = 18
Theme.SMALL_TEXT_SIZE = 16
Theme.HEADING_TEXT_SIZE = 15

type C = Fusion.Value<Color3>
Theme.COLORS = {} :: {
    MainBackground: C,
    MainText: C,
    DimmedText: C,
    ScrollBarBackground: C,
    ScrollBar: C,
    InputFieldBackground: C,
    Border: C,
    ButtonHover: C,
    Button: C,
    ButtonText: C,
    MainButton: C,
    MainContrast: C,
    MalleabilityCheck: C,
    OverlapCheck: C,
    DuplicateCheck: C,
}

-- Load colors from plugin settings
for k, v in DEFAULTS do
    local key = SETTING_PREFIX .. tostring(k) .. "Color"
    local color = StringToColor3(plugin:GetSetting(key)) or v
    local value = scope:Value(color)
    Theme.COLORS[k] = value
    scope:Observer(value):onChange(function()
        plugin:SetSetting(key, ExtractedUtil.Color3ToString_255(Fusion.peek(value)))
    end)
end

function Theme.Set(theme: string)
    for k, v in DEFAULTS do
        Theme.COLORS[k]:set(THEMES[theme][k] or v)
    end
end

-- On buttons that delete something
Theme.DANGER_COLOR = Color3.fromRGB(255, 143, 143)

Theme.font = scope:Value("Jura")
local function GetWeightVariantFromThemeFont(weight: Enum.FontWeight)
    return function(use)
        return Font.fromName(use(Theme.font), weight)
    end
end
-- Jura has thin lines, so every use is a step bolder than its name says
Theme.font_light = scope:Computed(GetWeightVariantFromThemeFont(Enum.FontWeight.Medium))
Theme.font_regular = scope:Computed(GetWeightVariantFromThemeFont(Enum.FontWeight.SemiBold))
Theme.font_bold = scope:Computed(GetWeightVariantFromThemeFont(Enum.FontWeight.Bold))
Theme.font_heading = Font.fromName("Michroma")

return Theme
