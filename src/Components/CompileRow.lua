-- One compile in the list of the history
local CompileHistory = require(script.Parent.Parent.Modules.CompileHistory)
local FormatAge = require(script.Parent.Parent.Modules.FormatAge)
local THEME = require(script.Parent.Parent.Theme)
local Fusion = require(script.Parent.Parent.Packages.fusion)

local Children, OnEvent = Fusion.Children, Fusion.OnEvent
type UsedAs<T> = Fusion.UsedAs<T>

local HEIGHT = 30
local BAR_WIDTH = 3 -- On the left of a picked one
local NAME_X = 11
local GAP = 9 -- On the right of each column
local PARTS_WIDTH = 78
local AGE_WIDTH = 72

local function CompileRow(
    scope: Fusion.Scope<typeof(Fusion)>,
    props: {
        Entry: CompileHistory.Entry,
        IsPicked: UsedAs<boolean>,
        IsNarrow: UsedAs<boolean>, -- There's only room for the name and the time
        Now: UsedAs<number>,
        LayoutOrder: UsedAs<number>,
        OnPressed: (input: InputObject?)->(),
    }
): Fusion.Child
    local COLORS = THEME.COLORS
    local hovering = scope:Value(false)

    local function Column(name: string, text: UsedAs<string>, width: number, right: number, visible: UsedAs<boolean>)
        return scope:New "TextLabel" {
            Name = name,
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -right, 0, 0),
            Size = UDim2.new(0, width, 1, 0),
            Visible = visible,
            Text = text,
            FontFace = THEME.font_regular,
            TextScaled = true,
            TextColor3 = COLORS.DimmedText,
            TextXAlignment = Enum.TextXAlignment.Right,
            [Children] = scope:New "UITextSizeConstraint" { MaxTextSize = THEME.SMALL_TEXT_SIZE },
        }
    end

    return scope:New "TextButton" {
        Name = "CompileRow",
        Text = "",
        AutoButtonColor = false,
        Size = UDim2.new(1, 0, 0, HEIGHT),
        LayoutOrder = props.LayoutOrder,
        BackgroundColor3 = COLORS.MainContrast,
        BackgroundTransparency = scope:Computed(function(use)
            return if use(props.IsPicked) then 0.85 elseif use(hovering) then 0.93 else 1
        end),
        [OnEvent "MouseEnter"] = function()
            hovering:set(true)
        end,
        [OnEvent "MouseLeave"] = function()
            hovering:set(false)
        end,
        [OnEvent "Activated"] = props.OnPressed,
        [Children] = {
            scope:New "Frame" {
                Name = "Line",
                BackgroundColor3 = COLORS.Border,
                BackgroundTransparency = 0.5,
                AnchorPoint = Vector2.new(0, 1),
                Position = UDim2.fromScale(0, 1),
                Size = UDim2.new(1, 0, 0, 1),
            },
            scope:New "Frame" {
                Name = "Bar",
                BackgroundColor3 = COLORS.MainContrast,
                Size = UDim2.new(0, BAR_WIDTH, 1, 0),
                Visible = props.IsPicked,
            },
            scope:New "TextLabel" {
                Name = "BuildName",
                BackgroundTransparency = 1,
                Position = UDim2.fromOffset(NAME_X, 0),
                Size = scope:Computed(function(use)
                    local columns = AGE_WIDTH + GAP * 2 + (if use(props.IsNarrow) then 0 else PARTS_WIDTH + GAP)
                    return UDim2.new(1, -NAME_X - columns, 1, 0)
                end),
                Text = scope:Computed(function(use)
                    use(CompileHistory.Entries) -- Changes when one is renamed
                    return props.Entry.Name
                end),
                FontFace = THEME.font_regular,
                TextSize = THEME.TEXT_SIZE,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextColor3 = COLORS.MainText,
                TextXAlignment = Enum.TextXAlignment.Left,
            },
            Column("Parts", `{CompileHistory.GetPartCount(props.Entry)} parts`, PARTS_WIDTH, AGE_WIDTH + GAP * 2, scope:Computed(function(use)
                return not use(props.IsNarrow)
            end)) :: any,
            Column("Age", scope:Computed(function(use)
                return FormatAge(CompileHistory.GetTime(props.Entry), use(props.Now))
            end), AGE_WIDTH, GAP, true) :: any,
        },
    }
end

return CompileRow
