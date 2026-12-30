-- What is in the window with the compile history: a 3D view of the build that was clicked, what can be
-- done with it, and the list of all compiles in this place
local Selection = game:GetService("Selection")

local CompileHistory = require(script.Parent.Parent.Modules.CompileHistory)
local Decompile = require(script.Parent.Parent.Modules.Decompile)
local ExtractedUtil = require(script.Parent.Parent.Modules.ExtractedUtil)
local FormatAge = require(script.Parent.Parent.Modules.FormatAge)
local OutputCode = require(script.Parent.Parent.Modules.OutputCode)
local PluginSettings = require(script.Parent.Parent.Modules.PluginSettings)
local THEME = require(script.Parent.Parent.Theme)
local Fusion = require(script.Parent.Parent.Packages.fusion)

local Children, OnEvent, peek = Fusion.Children, Fusion.OnEvent, Fusion.peek

type Entry = CompileHistory.Entry
type Picked = {[Entry]: true}

local VIEW_SHARE = 0.37 -- Of the height of the window
local VIEW_MARK_INSET = 9
local VIEW_MARK_LENGTH = 14
local CAPTION_X = 18
local CAPTION_Y = 14 -- From the bottom
local NAME_HEIGHT = 20
local CAPTION_HEIGHT = NAME_HEIGHT + THEME.SMALL_TEXT_SIZE + 2
local LIGHT_LAYERS = 18 -- Of the light behind the build. Where they overlap it is brightest.
local MAX_PARTS_IN_VIEW = 3000 -- Larger builds are only shown when the user asks for it, as it takes long
local NARROW_WIDTH = 290 -- Of the window
local HINT_SECONDS = 8
local SECONDS_BETWEEN_AGES = 15

local function GetNow(): number
    return DateTime.now().UnixTimestamp
end

local function CompileHistoryPage(
    scope: Fusion.Scope<typeof(Fusion)>,
    props: {
        Widget: DockWidgetPluginGui,
    }
): Fusion.Child
    local scope = scope:innerScope({
        Button = require(script.Parent.Button),
        CompileRow = require(script.Parent.CompileRow),
        CornerMarks = require(script.Parent.CornerMarks),
        ModelView = require(script.Parent.ModelView),
        ScrollingFrame = require(script.Parent.DynamicScrollingFrame),
        SectionHeader = require(script.Parent.SectionHeader),
    })
    local COLORS = THEME.COLORS
    local widget = props.Widget

    local is_open = scope:Value(widget.Enabled)
    widget:GetPropertyChangedSignal("Enabled"):Connect(function()
        is_open:set(widget.Enabled)
    end)
    local is_narrow = scope:Value(widget.AbsoluteSize.X < NARROW_WIDTH)
    widget:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        is_narrow:set(widget.AbsoluteSize.X < NARROW_WIDTH)
    end)

    -- How long ago each was
    local now = scope:Value(GetNow())
    local ages_thread = task.spawn(function()
        while true do
            task.wait(SECONDS_BETWEEN_AGES)
            if peek(is_open) then now:set(GetNow()) end
        end
    end)
    _G.plugin.Unloading:Connect(function()
        task.cancel(ages_thread)
    end)

    ----==== What is in the list, and which of those are picked ====----
    local search = scope:Value("")
    local found = scope:Computed(function(use): {Entry}
        local text = use(search):lower()
        local entries = {}
        for _, entry in use(CompileHistory.Entries) do
            if entry.Name:lower():find(text, 1, true) then
                table.insert(entries, entry)
            end
        end
        return entries
    end)
    local order_of = scope:Computed(function(use)
        local order = {}
        for i, entry in use(found) do
            order[entry] = i
        end
        return order
    end)

    local picked = scope:Value({} :: Picked)
    local last_clicked = scope:Value(nil :: Entry?)
    local range_start: Entry? = nil -- For Shift

    -- Without those that aren't in the list, so nothing happens to one that can't be seen
    local picked_entries = scope:Computed(function(use): {Entry}
        local entries = {}
        for _, entry in use(found) do
            if use(picked)[entry] then
                table.insert(entries, entry)
            end
        end
        return entries
    end)
    local viewed = scope:Computed(function(use): Entry?
        local entry = use(last_clicked)
        return if entry and table.find(use(picked_entries), entry) then entry else use(picked_entries)[1]
    end)
    local is_none_picked = scope:Computed(function(use)
        return #use(picked_entries) == 0
    end)

    local function PickOnly(entry: Entry?)
        picked:set(if entry then { [entry] = true } else {})
        last_clicked:set(entry)
        range_start = entry
    end

    local function OnRowPressed(entry: Entry, input: InputObject?)
        local function IsDown(key: Enum.ModifierKey): boolean
            return input ~= nil and input:IsModifierKeyDown(key)
        end
        local is_adding = IsDown(Enum.ModifierKey.Ctrl) or IsDown(Enum.ModifierKey.Meta)
        local from = if IsDown(Enum.ModifierKey.Shift) and range_start then table.find(peek(found), range_start) else nil

        if from then
            local to = table.find(peek(found), entry) or from
            local new_picked: Picked = if is_adding then table.clone(peek(picked)) else {}
            for i = math.min(from, to), math.max(from, to) do
                new_picked[peek(found)[i]] = true
            end
            picked:set(new_picked)
            last_clicked:set(entry)
        elseif is_adding then
            local new_picked = table.clone(peek(picked))
            new_picked[entry] = if new_picked[entry] then nil else true
            picked:set(new_picked)
            last_clicked:set(entry)
            range_start = entry
        else
            PickOnly(entry)
        end
    end

    local function PickAll()
        local new_picked: Picked = {}
        for _, entry in peek(found) do
            new_picked[entry] = true
        end
        picked:set(new_picked)
    end

    -- A new compile is what the user wants to see
    scope:Observer(CompileHistory.LastAdded):onChange(function()
        search:set("")
        now:set(GetNow())
        PickOnly(peek(CompileHistory.LastAdded))
    end)
    local function OnOpened()
        if not peek(is_open) then return end
        now:set(GetNow())
        if peek(is_none_picked) then
            PickOnly(peek(found)[1])
        end
    end
    scope:Observer(is_open):onChange(OnOpened)
    OnOpened()

    ----==== The view ====----
    local model = scope:Value(nil :: Model?)
    local note = scope:Value("") -- What is said when there's no model to see
    local is_large = scope:Value(false)
    local shown: Entry? = nil

    local function Show(entry: Entry?, even_if_large: boolean?)
        shown = entry
        local old_model = peek(model)
        model:set(nil)
        if old_model then old_model:Destroy() end

        is_large:set(entry ~= nil and not even_if_large and CompileHistory.GetPartCount(entry) > MAX_PARTS_IN_VIEW)
        if not entry then
            note:set("")
            return
        elseif peek(is_large) then
            return
        end

        note:set("Loading")
        -- Not right now, or the window would only show which one was clicked once a large build is done
        task.delay(0.03, function()
            if shown ~= entry then return end
            local new_model = CompileHistory.CreateModel(entry)
            if shown ~= entry then -- Another was clicked in the meantime
                if new_model then new_model:Destroy() end
                return
            end
            note:set(if new_model then "" else "This one can't be shown")
            model:set(new_model)
        end)
    end
    local function UpdateView()
        local entry = if peek(is_open) then peek(viewed) else nil
        if entry ~= shown then Show(entry) end
    end
    scope:Observer(viewed):onChange(UpdateView)
    scope:Observer(is_open):onChange(UpdateView)
    UpdateView()

    -- Said below the name for a few seconds
    local hint = scope:Value(nil :: string?)
    local hint_id = 0
    local function ShowHint(text: string)
        hint_id += 1
        local id = hint_id
        hint:set(text)
        task.delay(HINT_SECONDS, function()
            if id == hint_id then hint:set(nil) end
        end)
    end
    scope:Observer(viewed):onChange(function()
        hint:set(nil)
    end)

    ----==== What the buttons do ====----
    local renamed = scope:Value(nil :: {Entry}?) -- Those that are getting a new name now
    local name_box: TextBox? = nil

    local function Copy()
        local entries = peek(picked_entries)
        ExtractedUtil.HistoricEvent("CopyCompile", "Copy Compile", function()
            if PluginSettings.Get("ReplaceCompiles") then
                OutputCode.ClearOld()
            end
            for _, entry in entries do
                OutputCode.Show(CompileHistory.GetCode(entry), true)
            end
        end)
        ShowHint("Press Ctrl+C in the script to copy it")
    end

    local function DecompilePicked()
        local models = {}
        for _, entry in peek(picked_entries) do
            local decompiled = Decompile(CompileHistory.GetCode(entry), entry.Name, CompileHistory.GetCompiler(entry))
            if decompiled then table.insert(models, decompiled) end
        end
        if #models > 1 then
            Selection:Set(models)
        end
    end

    local function Rename()
        local entries = peek(picked_entries)
        renamed:set(entries)
        task.defer(function() -- The click on the button is over by then, it would take the focus away again
            if not name_box or peek(renamed) ~= entries then return end
            name_box:CaptureFocus()
            name_box.CursorPosition = #name_box.Text + 1
            name_box.SelectionStart = 1
        end)
    end

    local function OnRenamed(name: string, input: InputObject?)
        local entries = peek(renamed)
        if not entries then return end
        renamed:set(nil)
        if input and input.KeyCode == Enum.KeyCode.Escape then return end
        if #entries == 1 and entries[1].Name == name then return end
        CompileHistory.Rename(entries, name)
    end

    local function ShowInExplorer()
        Selection:Set(table.clone(peek(picked_entries)))
    end

    local function Delete()
        local entries = peek(picked_entries)
        local index = peek(order_of)[entries[1]]
        CompileHistory.Delete(entries)
        -- The one that took its place in the list
        PickOnly(peek(found)[math.min(index, #peek(found))])
    end

    ----==== The window ====----
    local function PickedButton(text: string, on_pressed: ()->(), share: number, index: number, options: {[string]: any}?): Fusion.Child
        local button = {
            Label = scope:Computed(function(use)
                local count = #use(picked_entries)
                return if count > 1 then `{text} {count}` else text
            end),
            OnPressed = on_pressed,
            Disabled = is_none_picked,
            Layout = {
                -- The gaps between the buttons are taken from all of them
                Position = UDim2.new(share * index, THEME.LIST_PADDING * share * index, 0, 0),
                Size = UDim2.new(share, -THEME.LIST_PADDING * (1 - share), 1, 0),
            },
        }
        for key, value in options or {} do
            button[key] = value
        end
        return scope:Button(button)
    end

    local function ButtonRow(height: number, layout_order: number, buttons: {Fusion.Child}): Fusion.Child
        return scope:New "Frame" {
            Name = "ButtonRow",
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, height),
            LayoutOrder = layout_order,
            [Children] = buttons,
        }
    end

    local caption_name = scope:Computed(function(use, scope: typeof(scope)): Fusion.Child
        name_box = nil
        local entries = use(renamed)
        if not entries then
            return scope:New "TextLabel" {
                Name = "BuildName",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, NAME_HEIGHT),
                Text = scope:Computed(function(use)
                    use(CompileHistory.Entries) -- Changes when one is renamed
                    local entry = use(viewed)
                    return if entry then entry.Name else ""
                end),
                FontFace = THEME.font_heading,
                TextSize = NAME_HEIGHT,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextColor3 = Color3.new(1, 1, 1),
                TextStrokeColor3 = COLORS.ScrollBarBackground,
                TextStrokeTransparency = 0.4,
                TextXAlignment = Enum.TextXAlignment.Left,
            }
        end

        local box; box = scope:New "TextBox" {
            Name = "NewName",
            BackgroundColor3 = COLORS.InputFieldBackground,
            BorderColor3 = COLORS.MainContrast,
            BorderSizePixel = 1,
            Size = UDim2.new(1, 0, 0, NAME_HEIGHT),
            Text = entries[1].Name,
            PlaceholderText = "New name",
            PlaceholderColor3 = COLORS.DimmedText,
            ClearTextOnFocus = false,
            FontFace = THEME.font_regular,
            TextSize = THEME.TEXT_SIZE,
            TextColor3 = COLORS.MainText,
            TextXAlignment = Enum.TextXAlignment.Left,
            [OnEvent "FocusLost"] = function(_, input: InputObject?)
                OnRenamed(box.Text, input)
            end,
            [Children] = scope:New "UIPadding" { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) },
        } :: TextBox
        name_box = box
        return box
    end)

    local function Note(text: Fusion.UsedAs<string>, visible: Fusion.UsedAs<boolean>?): Fusion.Child
        return scope:New "TextLabel" {
            Name = "Note",
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.45),
            Size = UDim2.new(1, -50, 0, THEME.SMALL_TEXT_SIZE * 3),
            Visible = visible,
            Text = text,
            TextWrapped = true,
            TextSize = THEME.SMALL_TEXT_SIZE,
            TextColor3 = COLORS.DimmedText,
            FontFace = THEME.font_regular,
        }
    end

    local light = {}
    for i = 1, LIGHT_LAYERS do
        local size = 1.7 * i / LIGHT_LAYERS -- Times the height of the view
        light[i] = scope:New "Frame" {
            Name = "Light",
            BackgroundColor3 = COLORS.ButtonHover,
            BackgroundTransparency = 0.91,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.45),
            Size = UDim2.fromScale(size, size),
            SizeConstraint = Enum.SizeConstraint.RelativeYY,
            [Children] = scope:New "UICorner" { CornerRadius = UDim.new(0.5, 0) },
        }
    end

    local view = scope:New "Frame" {
        Name = "View",
        BackgroundColor3 = COLORS.ScrollBarBackground,
        ClipsDescendants = true,
        Size = UDim2.fromScale(1, VIEW_SHARE),
        [Children] = {
            scope:New "UIGradient" {
                Color = ColorSequence.new(Color3.fromRGB(110, 110, 120), Color3.new(1, 1, 1)),
                Rotation = 90,
            },
            light :: any,
            scope:ModelView { Model = model, SpaceBelow = CAPTION_Y + CAPTION_HEIGHT },
            scope:CornerMarks {
                Color = COLORS.MainContrast,
                Outside = -VIEW_MARK_INSET,
                Length = VIEW_MARK_LENGTH,
                Transparency = 0.2,
            } :: any,
            Note(scope:Computed(function(use)
                if #use(CompileHistory.Entries) == 0 then
                    return "Every build that you compile is kept here"
                elseif use(is_none_picked) then
                    return "Click a compile in the list to see it"
                end
                return use(note)
            end), scope:Computed(function(use)
                return use(model) == nil and not use(is_large)
            end)),
            scope:Computed(function(use, scope: typeof(scope)): Fusion.Child
                if not use(is_large) then return nil end
                return scope:Button {
                    Label = "Show",
                    Small = true,
                    Layout = {
                        AnchorPoint = Vector2.new(0.5, 0.5),
                        Position = UDim2.fromScale(0.5, 0.45),
                        Size = UDim2.fromOffset(100, THEME.SMALL_BUTTON_HEIGHT),
                    },
                    OnPressed = function()
                        Show(peek(viewed), true)
                    end,
                }
            end),
            scope:New "Frame" {
                Name = "Caption",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(0, 1),
                Position = UDim2.new(0, CAPTION_X, 1, -CAPTION_Y),
                Size = UDim2.new(1, -CAPTION_X * 2, 0, CAPTION_HEIGHT),
                Visible = scope:Computed(function(use)
                    return not use(is_none_picked)
                end),
                [Children] = {
                    caption_name :: any,
                    scope:New "TextLabel" {
                        Name = "Detail",
                        BackgroundTransparency = 1,
                        AnchorPoint = Vector2.new(0, 1),
                        Position = UDim2.fromScale(0, 1),
                        Size = UDim2.new(1, 0, 0, THEME.SMALL_TEXT_SIZE),
                        Text = scope:Computed(function(use)
                            local entry = use(viewed)
                            if not entry then return "" end
                            if use(hint) then return use(hint) end
                            local kilobytes = math.ceil(CompileHistory.GetLength(entry) / 1024)
                            return `{CompileHistory.GetPartCount(entry)} parts · {kilobytes} KB · {FormatAge(CompileHistory.GetTime(entry), use(now), true)}`
                        end),
                        FontFace = THEME.font_regular,
                        TextScaled = true,
                        TextColor3 = scope:Computed(function(use)
                            return use(if use(hint) then COLORS.MainContrast else COLORS.DimmedText)
                        end),
                        TextStrokeColor3 = COLORS.ScrollBarBackground,
                        TextStrokeTransparency = 0.4,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        [Children] = scope:New "UITextSizeConstraint" { MaxTextSize = THEME.SMALL_TEXT_SIZE },
                    },
                },
            },
            scope:New "Frame" {
                Name = "Line",
                BackgroundColor3 = COLORS.Border,
                AnchorPoint = Vector2.new(0, 1),
                Position = UDim2.fromScale(0, 1),
                Size = UDim2.new(1, 0, 0, 1),
            },
        },
    }

    local HEIGHT_ABOVE_LIST = THEME.BUTTON_HEIGHT + THEME.SMALL_BUTTON_HEIGHT + THEME.HEADER_HEIGHT + THEME.ROW_HEIGHT
        + THEME.LIST_PADDING * 4

    local search_box = scope:New "TextBox" {
        Name = "Search",
        BackgroundColor3 = COLORS.InputFieldBackground,
        BorderColor3 = COLORS.Border,
        BorderSizePixel = 1,
        Position = UDim2.fromOffset(1, 1), -- The border is around it
        Size = UDim2.new(1, -2, 1, -2),
        Text = search,
        PlaceholderText = "Search",
        PlaceholderColor3 = COLORS.DimmedText,
        ClearTextOnFocus = false,
        FontFace = THEME.font_light,
        TextSize = THEME.TEXT_SIZE,
        TextColor3 = COLORS.MainText,
        TextXAlignment = Enum.TextXAlignment.Left,
        [Fusion.OnChange "Text"] = function(text: string)
            if text ~= peek(search) then search:set(text) end
        end,
        [Children] = scope:New "UIPadding" { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 4) },
    } :: TextBox

    local controls = scope:New "Frame" {
        Name = "Controls",
        BackgroundTransparency = 1,
        Position = UDim2.fromScale(0, VIEW_SHARE),
        Size = UDim2.fromScale(1, 1 - VIEW_SHARE),
        [Children] = {
            scope:New "UIPadding" {
                PaddingLeft = UDim.new(0, THEME.WINDOW_PADDING_X),
                PaddingRight = UDim.new(0, THEME.WINDOW_PADDING_X),
                PaddingTop = UDim.new(0, 12), -- The first button glows
                PaddingBottom = UDim.new(0, THEME.WINDOW_PADDING_Y),
            },
            scope:New "UIListLayout" {
                Padding = UDim.new(0, THEME.LIST_PADDING),
                SortOrder = Enum.SortOrder.LayoutOrder,
            },
            ButtonRow(THEME.BUTTON_HEIGHT, 1, {
                PickedButton("Copy", Copy, 1 / 2, 0, { Primary = true }),
                PickedButton("Decompile", DecompilePicked, 1 / 2, 1),
            }),
            ButtonRow(THEME.SMALL_BUTTON_HEIGHT, 2, {
                PickedButton("Rename", Rename, 1 / 3, 0, { Small = true }),
                PickedButton("Explorer", ShowInExplorer, 1 / 3, 1, { Small = true }),
                PickedButton("Delete", Delete, 1 / 3, 2, { Small = true, TextColor = THEME.DANGER_COLOR }),
            }),
            scope:SectionHeader {
                Text = "Compiles",
                Detail = scope:Computed(function(use)
                    local count = #use(picked_entries)
                    return if count > 1 then `{count} of {#use(found)}` else tostring(#use(found))
                end),
                Links = {
                    { Text = "All", OnPressed = PickAll },
                    { Text = "None", OnPressed = function() PickOnly(nil) end },
                },
                LayoutOrder = 3,
            },
            scope:New "Frame" {
                Name = "SearchHolder",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, THEME.ROW_HEIGHT),
                LayoutOrder = 4,
                [Children] = search_box,
            },
            scope:ScrollingFrame {
                Name = "List",
                ListPadding = UDim.new(0, 0),
                Padding = { Right = UDim.new(0, 5) },
                Layout = {
                    LayoutOrder = 5,
                    Size = UDim2.new(1, 0, 1, -HEIGHT_ABOVE_LIST),
                },
                [Children] = scope:ForValues(found, function(_, scope: typeof(scope), entry: Entry): Fusion.Child
                    return scope:CompileRow {
                        Entry = entry,
                        IsPicked = scope:Computed(function(use)
                            return use(picked)[entry] == true
                        end),
                        IsNarrow = is_narrow,
                        Now = now,
                        LayoutOrder = scope:Computed(function(use)
                            return use(order_of)[entry] or 0
                        end),
                        OnPressed = function(input: InputObject?)
                            OnRowPressed(entry, input)
                        end,
                    }
                end),
            },
        },
    }

    return { view, controls } :: any
end

return CompileHistoryPage
