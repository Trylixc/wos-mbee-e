-- A label with a line next to it, and a knob on that to drag from one end to the other
local THEME = require(script.Parent.Parent.Theme)
local Fusion = require(script.Parent.Parent.Packages.fusion)

local Children, OnEvent, Out, peek = Fusion.Children, Fusion.OnEvent, Fusion.Out, Fusion.peek
type UsedAs<T> = Fusion.UsedAs<T>

local LABEL_SHARE = 0.4
local KNOB_WIDTH = 9
local KNOB_HEIGHT = 17
local LINE_HEIGHT = 5
local END_SPACE = 12 -- Next to both ends of the line. There the mouse still counts, so the ends are easy to reach.

local function Slider(
    scope: Fusion.Scope<typeof(Fusion)>,
    props: {
        Label: UsedAs<string>,
        Value: UsedAs<number>, -- From 0 at the left end to 1 at the right end
        OnMoved: (value: number)->(),
        LayoutOrder: UsedAs<number>?,
    }
): Fusion.Child
    local COLORS = THEME.COLORS
    local hovering = scope:Value(false)
    local dragging = scope:Value(false)
    local place, size = scope:Value(Vector2.zero), scope:Value(Vector2.one)

    local value = scope:Computed(function(use)
        return math.clamp(use(props.Value), 0, 1)
    end)

    local function MoveTo(input: InputObject)
        local width = math.max(peek(size).X - END_SPACE * 2, 1)
        props.OnMoved(math.clamp((input.Position.X - peek(place).X - END_SPACE) / width, 0, 1))
    end

    return scope:New "Frame" {
        Name = "Slider",
        BackgroundTransparency = 1,
        LayoutOrder = props.LayoutOrder,
        Size = UDim2.new(1, 0, 0, THEME.SMALL_BUTTON_HEIGHT),
        [Children] = {
            scope:New "TextLabel" {
                Name = "Label",
                BackgroundTransparency = 1,
                Size = UDim2.fromScale(LABEL_SHARE, 1),
                Text = props.Label,
                FontFace = THEME.font_regular,
                TextColor3 = COLORS.MainText,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextScaled = true,
                [Children] = scope:New "UITextSizeConstraint" { MaxTextSize = THEME.TEXT_SIZE },
            },
            scope:New "TextButton" { -- A button, or dragging it could scroll or move something else
                Name = "Line",
                Text = "",
                AutoButtonColor = false,
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.fromScale(1, 0),
                Size = UDim2.new(1 - LABEL_SHARE, END_SPACE, 1, 0),
                [Out "AbsolutePosition"] = place,
                [Out "AbsoluteSize"] = size,

                [OnEvent "InputBegan"] = function(input: InputObject)
                    if input.UserInputType == Enum.UserInputType.MouseButton1 then
                        dragging:set(true)
                        MoveTo(input)
                    end
                end,
                [OnEvent "InputChanged"] = function(input: InputObject)
                    if input.UserInputType == Enum.UserInputType.MouseMovement and peek(dragging) then
                        MoveTo(input)
                    end
                end,
                [OnEvent "InputEnded"] = function(input: InputObject)
                    if input.UserInputType == Enum.UserInputType.MouseButton1 then
                        dragging:set(false)
                    end
                end,
                [OnEvent "MouseEnter"] = function()
                    hovering:set(true)
                end,
                -- Letting go of the button outside of it isn't noticed
                [OnEvent "MouseLeave"] = function()
                    hovering:set(false)
                    dragging:set(false)
                end,

                [Children] = {
                    scope:New "Frame" {
                        Name = "Background",
                        BackgroundColor3 = COLORS.InputFieldBackground,
                        BorderSizePixel = 1,
                        BorderColor3 = COLORS.Border,
                        AnchorPoint = Vector2.new(0, 0.5),
                        Position = UDim2.new(0, END_SPACE, 0.5, 0),
                        Size = UDim2.new(1, -END_SPACE * 2, 0, LINE_HEIGHT),
                        [Children] = {
                            scope:New "Frame" {
                                Name = "Filled",
                                BackgroundColor3 = COLORS.MainContrast,
                                BackgroundTransparency = 0.45,
                                BorderSizePixel = 0,
                                Size = scope:Computed(function(use)
                                    return UDim2.fromScale(use(value), 1)
                                end),
                            } :: any,
                            scope:New "Frame" {
                                Name = "Knob",
                                BorderSizePixel = 0,
                                BackgroundColor3 = scope:Computed(function(use)
                                    local color = use(COLORS.MainContrast)
                                    return if use(hovering) or use(dragging) then color:Lerp(Color3.new(1, 1, 1), 0.5) else color
                                end),
                                AnchorPoint = Vector2.new(0.5, 0.5),
                                Position = scope:Computed(function(use)
                                    return UDim2.fromScale(use(value), 0.5)
                                end),
                                Size = UDim2.fromOffset(KNOB_WIDTH, KNOB_HEIGHT),
                            },
                        },
                    },
                },
            },
        },
    }
end

return Slider
