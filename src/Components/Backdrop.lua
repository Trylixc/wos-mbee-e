-- The background of a window: dark space that gets a little lighter downwards, with faint stars
local THEME = require(script.Parent.Parent.Theme)
local Fusion = require(script.Parent.Parent.Packages.fusion)

local Children = Fusion.Children

local STAR_COUNT = 50
local STAR_SEED = 5 -- The same stars every time, picked because none of them clump together
local STAR_TRANSPARENCY = 0.75 -- Any brighter and they look like dots in the text
local TOP_BRIGHTNESS = Color3.fromRGB(98, 88, 100) -- The background color is multiplied by this at the top

local function Backdrop(
    scope: Fusion.Scope<typeof(Fusion)>,
    props: {
        Parent: Fusion.UsedAs<Instance>?,
    }
): Fusion.Child
    local random = Random.new(STAR_SEED)
    local stars = {}
    for i = 1, STAR_COUNT do
        local size = if random:NextNumber() < 0.25 then 2 else 1
        stars[i] = scope:New "Frame" {
            Name = "Star",
            BackgroundColor3 = if random:NextNumber() < 0.5 then THEME.COLORS.MainText else THEME.COLORS.MainContrast,
            BackgroundTransparency = STAR_TRANSPARENCY,
            Position = UDim2.fromScale(random:NextNumber(), random:NextNumber()),
            Size = UDim2.fromOffset(size, size),
            ZIndex = 0,
        }
    end

    return scope:New "Frame" {
        Name = "Backdrop",
        Parent = props.Parent,
        BackgroundColor3 = THEME.COLORS.MainBackground,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 0, -- Everything else in the window is 1 or higher
        [Children] = {
            scope:New "UIGradient" {
                Color = ColorSequence.new(TOP_BRIGHTNESS, Color3.new(1, 1, 1)),
                Rotation = 90,
            },
            stars :: any,
        },
    }
end

return Backdrop
