-- The page in the settings where the user fills in what new parts have
local AllParts = require(script.Parent.Parent.Modules.AllParts)
local PartDefaults = require(script.Parent.Parent.Modules.PartDefaults)
local UITemplates = require(script.Parent.Parent.Modules.UITemplates).UITemplates
local THEME = require(script.Parent.Parent.Theme)
local Fusion = require(script.Parent.Parent.Packages.fusion)

local Children = Fusion.Children

local INTRO = "New parts are the same as in the game. To change one, fill in its box. Clear the box to go back."

local function FindPartName(text: string): string?
    for name in AllParts:GetPartsHash() do
        if name:lower() == text:lower() then
            return name
        end
    end
    return nil
end

local function PartDefaultsPage(
    scope: Fusion.Scope<typeof(Fusion)>,
    props: {
        Open: Fusion.Value<boolean>,
        Padding: any, -- Around everything in the window
    }
): Fusion.Child
    local scope = scope:innerScope({
        Button = require(script.Parent.Button),
        CheckBox = require(script.Parent.Checkbox),
        ScrollingFrame = require(script.Parent.DynamicScrollingFrame),
        SectionHeader = require(script.Parent.SectionHeader),
        TextBox = require(script.Parent.TextBox),
    })
    local GAP = UDim.new(0, THEME.LIST_PADDING)
    local search = scope:Value("")

    local search_box = scope:TextBox {
        Text = search,
        PlaceholderText = "Any part",
        Label = { Text = "Find Part" },
        Layout = { LayoutOrder = 4 },
        onTextChange = function(text: string)
            search:set(text)
        end,
    } :: any
    UITemplates.ConnectBoxToAutocomplete(search_box:FindFirstChildOfClass("TextBox"), AllParts:GetBasePartList())

    local rows = scope:Computed(function(use, scope: typeof(scope)): Fusion.Child
        if not use(props.Open) then return nil end

        local part_name = FindPartName(use(search))
        local children = {}
        for i, row in if part_name then PartDefaults.GetRows(part_name) else PartDefaults.GetMainRows() do
            local value = PartDefaults.GetValue(row)
            if row.Type == "boolean" then
                children[i] = scope:CheckBox {
                    Label = row.Label,
                    Checked = value,
                    Layout = { LayoutOrder = i },
                }
            else
                children[i] = scope:TextBox {
                    Text = value,
                    PlaceholderText = if row.GameValue == "" then "Empty" else row.GameValue,
                    Options = row.Options,
                    Label = { Text = row.Label },
                    Layout = { LayoutOrder = i },
                    onTextChange = function(text: string)
                        value:set(text)
                    end,
                }
            end
        end
        return children
    end)

    return scope:New "Frame" {
        Name = "PartDefaults",
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Visible = props.Open,
        [Children] = scope:ScrollingFrame {
            ScrollingDirection = "Y",
            ListPadding = GAP,
            Padding = props.Padding,
            [Children] = {
                scope:Button {
                    Label = "Back",
                    Small = true,
                    Layout = { LayoutOrder = 1 },
                    OnPressed = function()
                        props.Open:set(false)
                    end,
                },
                scope:SectionHeader { Text = "Part Defaults", LayoutOrder = 2 },
                scope:New "TextLabel" {
                    Name = "Intro",
                    BackgroundTransparency = 1,
                    AutomaticSize = Enum.AutomaticSize.Y,
                    Size = UDim2.fromScale(1, 0),
                    LayoutOrder = 3,
                    Text = INTRO,
                    TextColor3 = THEME.COLORS.DimmedText,
                    TextSize = THEME.SMALL_TEXT_SIZE,
                    TextWrapped = true,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    FontFace = THEME.font_regular,
                },
                search_box,
                scope:New "Frame" {
                    Name = "Rows",
                    BackgroundTransparency = 1,
                    AutomaticSize = Enum.AutomaticSize.Y,
                    Size = UDim2.fromScale(1, 0),
                    LayoutOrder = 5,
                    [Children] = {
                        scope:New "UIListLayout" {
                            Padding = GAP,
                            SortOrder = Enum.SortOrder.LayoutOrder,
                        } :: Fusion.Child,
                        rows,
                    },
                },
                scope:Button {
                    Label = "Reset Part Defaults",
                    Layout = { LayoutOrder = 6 },
                    OnPressed = PartDefaults.Reset,
                },
            },
        },
    }
end

return PartDefaultsPage
