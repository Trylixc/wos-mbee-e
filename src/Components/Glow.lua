-- A soft light around the thing next to it. Put it before that thing, in a frame of the same size.
local THEME = require(script.Parent.Parent.Theme)
local Fusion = require(script.Parent.Parent.Packages.fusion)

-- One frame per layer, from the smallest to the largest. Where they overlap it is brightest.
local LAYER_TRANSPARENCY = {0.82, 0.88, 0.93, 0.96}

local function Glow(
    scope: Fusion.Scope<typeof(Fusion)>,
    props: {
        Reach: number, -- How many pixels it goes outside
        Visible: Fusion.UsedAs<boolean>?,
    }
): Fusion.Child
    local layers = {}
    for i, transparency in LAYER_TRANSPARENCY do
        local reach = math.round(props.Reach * i / #LAYER_TRANSPARENCY)
        layers[i] = scope:New "Frame" {
            Name = "Glow",
            BackgroundColor3 = THEME.COLORS.MainContrast,
            BackgroundTransparency = transparency,
            Position = UDim2.fromOffset(-reach, -reach),
            Size = UDim2.new(1, reach * 2, 1, reach * 2),
            Visible = props.Visible,
            [Fusion.Children] = scope:New "UICorner" { CornerRadius = UDim.new(0, reach) },
        }
    end
    return layers
end

return Glow
