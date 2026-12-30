local THEME = require(script.Parent.Parent.Theme)
local Fusion = require(script.Parent.Parent.Packages.fusion)
local Glow = require(script.Parent.Glow)

local Children, OnEvent, peek = Fusion.Children, Fusion.OnEvent, Fusion.peek
type UsedAs<T> = Fusion.UsedAs<T>

local BOX_SIZE = 17
local GLOW_REACH = 5
local FILL_INSET = 4 -- The space between the outline and the fill of a checked box

local function Checkbox(
    scope: Fusion.Scope<typeof(Fusion)>,
    props: {
        Label: UsedAs<string>?,
        Checked: Fusion.Value<boolean>,
        Parent: UsedAs<Instance>?,
        Layout: {
            LayoutOrder: UsedAs<number>?,
            Position: UsedAs<UDim2>?,
            AnchorPoint: UsedAs<Vector2>?,
            ZIndex: UsedAs<number>?,
            Size: UsedAs<UDim2>?,
        }?,
    }
): Fusion.Child
    local COLORS = THEME.COLORS
    local layout = props.Layout or {}
    local hovering = scope:Value(false)

    -- The whole row can be clicked
    return scope:New "TextButton" {
        Name = props.Label,
        Text = "",
        BackgroundTransparency = 1,
        Parent = props.Parent,

        LayoutOrder = layout.LayoutOrder,
        Position = layout.Position,
        AnchorPoint = layout.AnchorPoint,
        ZIndex = layout.ZIndex,
        Size = layout.Size or UDim2.new(1, 0, 0, THEME.ROW_HEIGHT),

        [OnEvent "MouseEnter"] = function()
            hovering:set(true)
        end,
        [OnEvent "MouseLeave"] = function()
            hovering:set(false)
        end,
        [OnEvent "Activated"] = function()
            props.Checked:set(not peek(props.Checked))
        end,

        [Children] = {
            scope:New "TextLabel" {
                Name = "Label",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, -BOX_SIZE - 8, 1, 0),
                Text = props.Label,
                RichText = true,
                FontFace = THEME.font_regular,
                TextColor3 = COLORS.MainText,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextScaled = true,
                [Children] = scope:New "UITextSizeConstraint" { MaxTextSize = THEME.TEXT_SIZE },
            },
            scope:New "Frame" {
                Name = "BoxHolder",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -2, 0.5, 0), -- Room for the outline
                Size = UDim2.fromOffset(BOX_SIZE, BOX_SIZE),
                [Children] = {
                    Glow(scope, { Reach = GLOW_REACH, Visible = props.Checked }) :: any,
                    scope:New "Frame" {
                        Name = "Box",
                        BackgroundColor3 = COLORS.InputFieldBackground,
                        Size = UDim2.fromScale(1, 1),
                        [Children] = {
                            scope:New "UIStroke" {
                                Thickness = 1.5,
                                Color = scope:Computed(function(use)
                                    return use(if use(props.Checked) or use(hovering) then COLORS.MainContrast else COLORS.DimmedText)
                                end),
                            },
                            scope:New "Frame" {
                                Name = "Fill",
                                BackgroundColor3 = COLORS.MainContrast,
                                AnchorPoint = Vector2.new(0.5, 0.5),
                                Position = UDim2.fromScale(0.5, 0.5),
                                Size = UDim2.new(1, -FILL_INSET * 2, 1, -FILL_INSET * 2),
                                Visible = props.Checked,
                            },
                        },
                    },
                },
            },
        },
    }
end

return Checkbox
