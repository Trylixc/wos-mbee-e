-- A button with a mark in each corner. A primary button is filled with the accent color and glows.
local THEME = require(script.Parent.Parent.Theme)
local Fusion = require(script.Parent.Parent.Packages.fusion)
local CornerMarks = require(script.Parent.CornerMarks)
local Glow = require(script.Parent.Glow)

local Children, OnEvent = Fusion.Children, Fusion.OnEvent
type UsedAs<T> = Fusion.UsedAs<T>

local MARK_LENGTH = 8
local SMALL_MARK_LENGTH = 5
local PRIMARY_MARK_OFFSET = 3 -- How far the marks of a primary button are outside of it
local GLOW_REACH = 8
local PRIMARY_HOVER_WHITE = 0.35 -- How much white is mixed in while the mouse is over it

local function Button(
    scope: Fusion.Scope<typeof(Fusion)>,
    props: {
        Label: UsedAs<string>,
        OnPressed: ()->(),
        Parent: UsedAs<Instance>?,
        Primary: boolean?,
        Small: boolean?,
        Disabled: UsedAs<boolean>?, -- Grayed out, and nothing happens when it's pressed
        TextColor: UsedAs<Color3>?,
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
    local mark_length = if props.Small then SMALL_MARK_LENGTH else MARK_LENGTH
    local hovering = scope:Value(false)
    local held = scope:Value(false)
    local filled = scope:Computed(function(use) -- With the accent color
        return props.Primary and not use(props.Disabled)
    end)

    return scope:New "Frame" {
        Name = props.Label,
        BackgroundTransparency = 1,
        Parent = props.Parent,

        LayoutOrder = layout.LayoutOrder,
        Position = layout.Position,
        AnchorPoint = layout.AnchorPoint,
        ZIndex = layout.ZIndex,
        Size = layout.Size or UDim2.new(1, 0, 0, if props.Small then THEME.SMALL_BUTTON_HEIGHT else THEME.BUTTON_HEIGHT),

        [Children] = {
            if props.Primary then Glow(scope, { Reach = GLOW_REACH, Visible = filled }) :: any else nil,
            scope:New "TextButton" {
                Name = "Button",
                Text = "",
                Size = UDim2.fromScale(1, 1),
                BackgroundColor3 = scope:Computed(function(use)
                    if use(props.Disabled) then return use(COLORS.Button) end
                    if props.Primary then
                        local white = if use(held) then 1 elseif use(hovering) then PRIMARY_HOVER_WHITE else 0
                        return use(COLORS.MainContrast):Lerp(Color3.new(1, 1, 1), white)
                    end
                    return use(if use(held) then COLORS.MainButton elseif use(hovering) then COLORS.ButtonHover else COLORS.Button)
                end),

                [OnEvent "MouseEnter"] = function()
                    hovering:set(true)
                end,
                [OnEvent "MouseLeave"] = function()
                    hovering:set(false)
                    held:set(false)
                end,
                [OnEvent "MouseButton1Down"] = function()
                    held:set(true)
                end,
                [OnEvent "MouseButton1Up"] = function()
                    held:set(false)
                end,
                [OnEvent "Activated"] = function()
                    if Fusion.peek(props.Disabled) then return end
                    props.OnPressed()
                end,

                [Children] = {
                    -- Not the button's own text, as that couldn't keep clear of the marks
                    scope:New "TextLabel" {
                        Name = "Label",
                        BackgroundTransparency = 1,
                        AnchorPoint = Vector2.new(0.5, 0.5),
                        Position = UDim2.fromScale(0.5, 0.5),
                        Size = UDim2.new(1, -mark_length * 2, 1, -2),
                        Text = props.Label,
                        FontFace = THEME.font_bold,
                        TextScaled = true,
                        TextColor3 = scope:Computed(function(use)
                            if use(props.Disabled) then return use(COLORS.DimmedText) end
                            if props.Primary or use(held) then return use(COLORS.ButtonText) end
                            return use(props.TextColor or COLORS.MainText)
                        end),
                        [Children] = scope:New "UITextSizeConstraint" {
                            MaxTextSize = if props.Small then THEME.SMALL_TEXT_SIZE else THEME.BUTTON_TEXT_SIZE,
                        },
                    },
                    CornerMarks(scope, {
                        Color = scope:Computed(function(use)
                            if use(props.Disabled) then return use(COLORS.Border) end
                            return if props.Primary then Color3.new(1, 1, 1) else use(COLORS.MainContrast)
                        end),
                        Outside = scope:Computed(function(use)
                            return if use(filled) then PRIMARY_MARK_OFFSET else 0
                        end),
                        Length = mark_length,
                    }) :: any,
                },
            },
        },
    }
end

return Button
