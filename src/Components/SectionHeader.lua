-- The name of a group of controls, with a line under it
local THEME = require(script.Parent.Parent.Theme)
local Fusion = require(script.Parent.Parent.Packages.fusion)

local Children = Fusion.Children

local function SectionHeader(
    scope: Fusion.Scope<typeof(Fusion)>,
    props: {
        Text: string,
        LayoutOrder: number?,
        Parent: Fusion.UsedAs<Instance>?,
    }
): Fusion.Child
    return scope:New "Frame" {
        Name = props.Text .. "Header",
        Parent = props.Parent,
        BackgroundTransparency = 1,
        LayoutOrder = props.LayoutOrder,
        Size = UDim2.new(1, 0, 0, THEME.HEADER_HEIGHT),
        [Children] = {
            scope:New "TextLabel" {
                Name = "Label",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 1, -3),
                Text = props.Text:upper(),
                FontFace = THEME.font_heading,
                TextScaled = true, -- Only ever smaller than the size below, for long names
                TextColor3 = THEME.COLORS.MainContrast,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextYAlignment = Enum.TextYAlignment.Bottom,
                [Children] = scope:New "UITextSizeConstraint" { MaxTextSize = THEME.HEADING_TEXT_SIZE },
            },
            scope:New "Frame" {
                Name = "Line",
                BackgroundColor3 = THEME.COLORS.Border,
                AnchorPoint = Vector2.new(0, 1),
                Position = UDim2.fromScale(0, 1),
                Size = UDim2.new(1, 0, 0, 1),
            },
        },
    }
end

return SectionHeader
