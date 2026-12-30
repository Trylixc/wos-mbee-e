local UITemplates = require(script.Parent.Parent.Modules.UITemplates).UITemplates

local THEME = require(script.Parent.Parent.Theme)
local Fusion = require(script.Parent.Parent.Packages.fusion)
local Children, peek = Fusion.Children, Fusion.peek
local Out = Fusion.Out
type UsedAs<T> = Fusion.UsedAs<T>

-- The label gets more of the width than the box, or longer names become tiny in a narrow window
local LABEL_SHARE = 0.6

local function TextBox(
    scope: Fusion.Scope<typeof(Fusion)>,
    props: {
        Text: UsedAs<string>,
        onTextChange: (text: string)->()?,
        Options: UsedAs<{[any]: string}>?,
        PlaceholderText: UsedAs<string>?,

        Parent: UsedAs<Instance>?,
        Layout: {
            LayoutOrder: UsedAs<number>?,
            Position: UsedAs<UDim2>?,
            AnchorPoint: UsedAs<Vector2>?,
            ZIndex: UsedAs<number>?,
            Size: UsedAs<UDim2>?,
            AutomaticSize: UsedAs<Enum.AutomaticSize>?,
        }?,
        Box: {
            BackgroundColor3: UsedAs<Color3>?,
            TextColor3: UsedAs<Color3>?,
        }?,
        Label: {
            Text: UsedAs<string>?,
            TextColor3: UsedAs<Color3>?,
            Outlined: boolean?, -- For a label on top of something else
        }?
    }
): Fusion.Child
    props.Layout = props.Layout or {}; assert(props.Layout)
    props.Box = props.Box or {}; assert(props.Box)
    props.Label = props.Label or {}; assert(props.Label)
    local tips_open = scope:Value(false)
    local holder_size = scope:Value(UDim2.fromOffset(30, 30))

    local proxy_text_value = scope:Value(peek(props.Text))

    -- TODO: Implement real tips thing instead of extracting this and manually running the cursed mbe function on it
    local Box = scope:New "TextBox" {
        Name = props.Label.Text,
        Size = UDim2.new(1 - LABEL_SHARE, 0, 1, -2),
        Text = proxy_text_value,
        PlaceholderText = props.PlaceholderText or "Input...",
        TextColor3 = props.Box.TextColor3 or THEME.COLORS.MainText,
        PlaceholderColor3 = THEME.COLORS.DimmedText,
        BackgroundColor3 = props.Box.BackgroundColor3 or THEME.COLORS.InputFieldBackground,
        BorderSizePixel = 1,
        BorderColor3 = THEME.COLORS.Border,
        FontFace = THEME.font_light,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextScaled = true,
        ClearTextOnFocus = false,
        LayoutOrder = 2,

        -- [OnEvent "MouseEnter"] = function()
        --     tips_open:set(true)
        -- end,
        -- [OnEvent "MouseLeave"] = function()
        --     tips_open:set(false)
        -- end,

        [Children] = {
            scope:New "UIFlexItem" { FlexMode = Enum.UIFlexMode.Shrink },
            scope:New "UITextSizeConstraint" { MaxTextSize = THEME.TEXT_SIZE },
            scope:New "UIPadding" { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 4) },
            -- props.Options and scope:New "ScrollingFrame" {

            --     [Children] = {
            --         scope:New "UIListLayout" {},
            --         scope:ForValues(props.Options, function(use, scope, option)
            --             return scope:New "TextButton" {
            --                 BorderSizePixel = 1,
            --                 Size = scope:Computed(function(use)
            --                     return UDim2.new(1, 0, 0, use(holder_size).Y)
            --                 end),
            --                 Text = tostring(option),
            --                 Name = tostring(option),
            --                 FontFace = THEME.font_light,
            --                 TextXAlignment = Enum.TextXAlignment.Left,
            --                 TextScaled = true,
                            
            --                 BackgroundColor3 = THEME.COLORS.Button,
            --                 BorderColor3 = THEME.COLORS.Border,
            --                 TextColor3 = THEME.COLORS.ButtonText,

            --                 [OnEvent "Activated"] = function()
            --                     props.Text:set(option)
            --                 end,
            --             }
            --         end),
            --     }
            -- },
            -- if props.Options then scope:Computed(function(use)
            --     if use(tips_open) == false then return end
            -- end) else nil,
        },
    } :: TextBox


    -- Only text that the user puts in counts as a change, not text the plugin sets. The changed
    -- signal can arrive after the plugin is done setting it, so compare the text itself.
    local handled_text = Box.Text
    scope:Observer(props.Text):onChange(function()
        -- In this order, as the signal can also arrive during the set
        handled_text = peek(props.Text)
        proxy_text_value:set(handled_text)
    end)
    if props.onTextChange then       
        table.insert(scope, Box:GetPropertyChangedSignal("Text"):Connect(function()
            if Box.Text == handled_text then return end
            handled_text = Box.Text
            props.onTextChange(Box.Text)
        end))
    end

    if props.Options then
        UITemplates.CreateTipBoxes(Box :: any, props.Options)
    end
    local container = scope:New "Frame" {
        Name = "Holder",
        BackgroundTransparency = 1,
        Parent = props.Parent,

        LayoutOrder = props.Layout.LayoutOrder,
        Position = props.Layout.Position,
        AnchorPoint = props.Layout.AnchorPoint,
        ZIndex = props.Layout.ZIndex,
        Size = props.Layout.Size or UDim2.new(1, 0, 0, THEME.ROW_HEIGHT),
        AutomaticSize = props.Layout.AutomaticSize,

        [Out "AbsoluteSize"] = holder_size,

        [Children] = {
            scope:New "UIListLayout" {
                FillDirection = Enum.FillDirection.Horizontal,
                VerticalAlignment = Enum.VerticalAlignment.Center,
                SortOrder = Enum.SortOrder.LayoutOrder,
            },
            scope:New "UIPadding" { PaddingRight = UDim.new(0, 1) }, -- For the border of the box
            scope:New "TextLabel" {
                Name = "Label",
                BackgroundTransparency = 1,
                Size = UDim2.fromScale(LABEL_SHARE, 1),
                Text = props.Label.Text,
                RichText = true,
                FontFace = THEME.font_regular,
                TextColor3 = props.Label.TextColor3 or THEME.COLORS.MainText,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextScaled = true,
                TextStrokeTransparency = if props.Label.Outlined then 0 else 1,
                TextStrokeColor3 = THEME.COLORS.MainBackground,
                ClipsDescendants = true,
                LayoutOrder = 1,
                [Children] = {
                    scope:New "UIFlexItem" { FlexMode = Enum.UIFlexMode.Shrink },
                    scope:New "UITextSizeConstraint" { MaxTextSize = THEME.TEXT_SIZE },
                    scope:New "UIPadding" { PaddingRight = UDim.new(0, 6) },
                },
            },
            Box,
        },
    } :: Frame
    holder_size:set(container.AbsoluteSize)


    return container
end

return TextBox