-- The name of a group of controls, with a line under it
local THEME = require(script.Parent.Parent.Theme)
local Fusion = require(script.Parent.Parent.Packages.fusion)

local Children, OnEvent, Out = Fusion.Children, Fusion.OnEvent, Fusion.Out
type UsedAs<T> = Fusion.UsedAs<T>

local LINE_GAP = 3 -- Between the text and the line
local LINK_GAP = 14

local function Link(
    scope: Fusion.Scope<typeof(Fusion)>,
    props: { Text: string, OnPressed: ()->(), LayoutOrder: number }
): Fusion.Child
    local hovering = scope:Value(false)
    return scope:New "TextButton" {
        Name = props.Text,
        BackgroundTransparency = 1,
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.fromScale(0, 1),
        LayoutOrder = props.LayoutOrder,
        Text = props.Text,
        FontFace = THEME.font_regular,
        TextSize = THEME.SMALL_TEXT_SIZE,
        TextColor3 = scope:Computed(function(use)
            return use(if use(hovering) then THEME.COLORS.MainText else THEME.COLORS.MainContrast)
        end),
        TextYAlignment = Enum.TextYAlignment.Bottom,
        [OnEvent "MouseEnter"] = function()
            hovering:set(true)
        end,
        [OnEvent "MouseLeave"] = function()
            hovering:set(false)
        end,
        [OnEvent "Activated"] = function()
            props.OnPressed()
        end,
    }
end

local function SectionHeader(
    scope: Fusion.Scope<typeof(Fusion)>,
    props: {
        Text: string,
        Detail: UsedAs<string>?, -- After the text, dimmed
        Links: {{Text: string, OnPressed: ()->()}}?, -- On the right
        LayoutOrder: number?,
        Parent: UsedAs<Instance>?,
    }
): Fusion.Child
    local links_size = scope:Value(Vector2.zero)
    local links = {}
    for i, link in props.Links or {} do
        links[i] = Link(scope, { Text = link.Text, OnPressed = link.OnPressed, LayoutOrder = i })
    end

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
                Size = scope:Computed(function(use)
                    local links_width = if #links > 0 then use(links_size).X + LINK_GAP else 0
                    return UDim2.new(1, -links_width, 1, -LINE_GAP)
                end),
                RichText = props.Detail ~= nil,
                Text = scope:Computed(function(use)
                    if not props.Detail then return props.Text:upper() end
                    return `{props.Text:upper()}  <font color="#{use(THEME.COLORS.DimmedText):ToHex()}">{use(props.Detail)}</font>`
                end),
                FontFace = THEME.font_heading,
                TextScaled = true, -- Only ever smaller than the size below, for long names
                TextColor3 = THEME.COLORS.MainContrast,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextYAlignment = Enum.TextYAlignment.Bottom,
                [Children] = scope:New "UITextSizeConstraint" { MaxTextSize = THEME.HEADING_TEXT_SIZE },
            },
            if #links > 0 then scope:New "Frame" {
                Name = "Links",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.fromScale(1, 0),
                AutomaticSize = Enum.AutomaticSize.X,
                Size = UDim2.new(0, 0, 1, -LINE_GAP),
                [Out "AbsoluteSize"] = links_size,
                [Children] = {
                    scope:New "UIListLayout" {
                        FillDirection = Enum.FillDirection.Horizontal,
                        Padding = UDim.new(0, LINK_GAP),
                        SortOrder = Enum.SortOrder.LayoutOrder,
                    },
                    links :: any,
                },
            } :: any else nil,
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
