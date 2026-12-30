-- Covers its window and asks to pick one of a few options
local THEME = require(script.Parent.Parent.Theme)
local Fusion = require(script.Parent.Parent.Packages.fusion)

local Children = Fusion.Children

local MAX_WIDTH = 300
local ABOVE_EVERYTHING = 100 -- ZIndex

local function ChoiceDialog(
    scope: Fusion.Scope<typeof(Fusion)>,
    props: {
        Title: string,
        Options: {string},
        GetSelected: ()->string?, -- The option that is in use now, asked each time the dialog opens
        OnChosen: (option: string)->(),
        Open: Fusion.Value<boolean>,
        Parent: Fusion.UsedAs<Instance>?,
    }
): Fusion.Child
    local scope = scope:innerScope({
        Button = require(script.Parent.Button),
        SectionHeader = require(script.Parent.SectionHeader),
    })

    return scope:New "TextButton" { -- A button, so that nothing under it can be clicked
        Name = "ChoiceDialog",
        Parent = props.Parent,
        BackgroundColor3 = THEME.COLORS.ScrollBarBackground,
        BackgroundTransparency = 0.25,
        Size = UDim2.fromScale(1, 1),
        ZIndex = ABOVE_EVERYTHING,
        Visible = props.Open,
        [Children] = scope:Computed(function(use, scope: typeof(scope)): Fusion.Child?
            if not use(props.Open) then return nil end

            local selected = props.GetSelected()
            local buttons = {}
            for i, option in props.Options do
                buttons[i] = scope:Button {
                    Label = option,
                    Primary = option == selected,
                    Layout = { LayoutOrder = i },
                    OnPressed = function()
                        props.Open:set(false)
                        props.OnChosen(option)
                    end,
                }
            end

            return scope:New "Frame" {
                Name = "Panel",
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.new(1, -THEME.WINDOW_PADDING_X * 2, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundColor3 = THEME.COLORS.MainBackground,
                [Children] = {
                    scope:New "UISizeConstraint" { MaxSize = Vector2.new(MAX_WIDTH, math.huge) },
                    scope:New "UIStroke" { Color = THEME.COLORS.Border },
                    scope:New "UIPadding" {
                        PaddingBottom = UDim.new(0, 14),
                        PaddingLeft = UDim.new(0, 14),
                        PaddingRight = UDim.new(0, 14),
                        PaddingTop = UDim.new(0, 8),
                    },
                    scope:New "UIListLayout" {
                        Padding = UDim.new(0, 10),
                        SortOrder = Enum.SortOrder.LayoutOrder,
                    },
                    scope:SectionHeader { Text = props.Title, LayoutOrder = 0 },
                    buttons :: any,
                    scope:Button {
                        Label = "Cancel",
                        Small = true,
                        Layout = { LayoutOrder = #buttons + 1 },
                        OnPressed = function()
                            props.Open:set(false)
                        end,
                    },
                },
            }
        end),
    }
end

return ChoiceDialog
