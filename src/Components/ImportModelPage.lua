-- What is in the window for importing a 3D model: a 3D view of the parts it's rebuilt out of, and what
-- can be chosen for that
local Selection = game:GetService("Selection")
local StudioService = game:GetService("StudioService")

local AllParts = require(script.Parent.Parent.Modules.AllParts)
local Compilers = require(script.Parent.Parent.Modules.Compilers)
local ExtractedUtil = require(script.Parent.Parent.Modules.ExtractedUtil)
local Logger = require(script.Parent.Parent.Modules.Logger)
local ModelImport = require(script.Parent.Parent.Modules.ModelImport)
local CreateModel = require(script.Parent.Parent.Modules.ModelImport.CreateModel)
local CutParts = require(script.Parent.Parent.Modules.ModelImport.CutParts)
local FindWelds = require(script.Parent.Parent.Modules.ModelImport.FindWelds)
local GetPartSpecs = require(script.Parent.Parent.Modules.ModelImport.GetPartSpecs)
local PluginSettings = require(script.Parent.Parent.Modules.PluginSettings)
local UITemplates = require(script.Parent.Parent.Modules.UITemplates).UITemplates
local THEME = require(script.Parent.Parent.Theme)
local Fusion = require(script.Parent.Parent.Packages.fusion)

local Children, peek = Fusion.Children, Fusion.peek

type Result = {
    Specs: {GetPartSpecs.PartSpec},
    Floating: number, -- How many groups of parts don't touch the rest
    IsOverLimit: boolean, -- It takes more parts than what was asked for, as they can't be any larger
    Material: BasePart,
    Size: Vector3,
}

local VIEW_MARK_INSET = 9
local VIEW_MARK_LENGTH = 14
local CAPTION_X = 18
local CAPTION_Y = 14 -- From the bottom
local NAME_HEIGHT = 20
local CAPTION_HEIGHT = NAME_HEIGHT + THEME.SMALL_TEXT_SIZE + 2
local LIGHT_LAYERS = 18 -- Of the light behind the model. Where they overlap it is brightest.

local FILE_TYPES = { "stl", "obj" }
local WORK_SECONDS = 0.012 -- How long it works before Studio gets to do something else
local TYPING_SECONDS = 0.4 -- So that not every digit of a number starts it all over
local MAX_TRIES = 8 -- To stay within the number of parts when some are too large for the material

local MIN_PARTS, MAX_PARTS = 10, 5000
local MIN_SIZE, MAX_SIZE = 1, 2000 -- Studs
local MIN_THICKNESS, MAX_THICKNESS = 0.05, 50 -- Studs
local MIN_SIDE = 0.05 -- Studs. Nothing gets smaller than this.
local MIN_SIDE_SHARE = 0.001 -- Nor than this, compared to the longest side. So large sizes can all use the same pieces.
local HOPELESS_SHARE = 0.9 -- Of the parts asked for. If it takes this many when all are as large as possible, stop trying.
local SLIDER_MIN, SLIDER_MAX = 10, MAX_SIZE -- Studs, for the longest side
local MAX_MATERIAL_MATCHES = 32

-- Which side goes up. "Tip Over" goes through all of them.
local SIDES = {
    CFrame.identity,
    CFrame.Angles(-math.pi / 2, 0, 0), -- For files where Z is up, as for 3D printers
    CFrame.Angles(0, 0, math.pi / 2),
    CFrame.Angles(math.pi, 0, 0),
    CFrame.Angles(math.pi / 2, 0, 0),
    CFrame.Angles(0, 0, -math.pi / 2),
}
local SIDE_FOR_Z_UP = 2

local function GetNumber(key: string, min: number, max: number): number
    local number = tonumber(PluginSettings.Get(key)) or tonumber(PluginSettings.Info[key].Default) :: number
    return if number == number then math.clamp(number, min, max) else min
end

local function GetMaterial(): BasePart
    local materials = ExtractedUtil.FindMaterials(PluginSettings.Get("ImportMaterial"))
    if materials[1] and #materials <= MAX_MATERIAL_MATCHES then return materials[1] end
    return AllParts:GetPartsHash()[PluginSettings.Info.ImportMaterial.Default].Instance
end

--- The slider goes up by the same factor everywhere, or all smaller sizes would be in the first bit of it
local function GetSliderPlace(size: number): number
    return math.log(size / SLIDER_MIN) / math.log(SLIDER_MAX / SLIDER_MIN)
end
local function GetSliderSize(place: number): number
    local size = SLIDER_MIN * (SLIDER_MAX / SLIDER_MIN) ^ place
    local step = 10 ^ (math.floor(math.log10(size) + 1e-9) - 1) -- Only the first two digits, such as 120 or 130
    return math.round(size / step) * step
end

local function FormatNumber(number: number): string
    return (string.format("%.1f", number):gsub("%.0$", ""))
end

local function ImportModelPage(scope: Fusion.Scope<typeof(Fusion)>, props: {}): Fusion.Child
    local scope = scope:innerScope({
        Button = require(script.Parent.Button),
        Slider = require(script.Parent.Slider),
        CornerMarks = require(script.Parent.CornerMarks),
        ModelView = require(script.Parent.ModelView),
        SectionHeader = require(script.Parent.SectionHeader),
        TextBox = require(script.Parent.TextBox),
    })
    local COLORS = THEME.COLORS

    local name = scope:Value("")
    local imported = scope:Value(nil :: ModelImport.ImportedModel?)
    local side = scope:Value(1)
    local model = scope:Value(nil :: Model?) -- What's in the view
    local result = scope:Value(nil :: Result?)
    local work = scope:Value(nil :: string?) -- What it's doing now
    local problem = scope:Value(nil :: string?)

    ----==== Work that takes long ====----
    local job_id = 0
    --- Runs `callback` and stops what was still running before that. `callback` gets a function to call now
    --- and then, which gives Studio some time, and which doesn't return if it was stopped meanwhile.
    local function Work(text: string, callback: (pause: ()->())->())
        job_id += 1
        local id = job_id
        work:set(text)
        problem:set(nil)

        local started = os.clock()
        local function pause()
            if os.clock() - started < WORK_SECONDS then return end
            task.wait()
            if id ~= job_id then error("Stopped") end
            started = os.clock()
        end
        task.spawn(function()
            local success, err: any = pcall(callback, pause)
            if id ~= job_id then return end
            work:set(nil)
            if success then return end
            if typeof(err) == "table" and err.Problem then
                problem:set(err.Problem)
            else
                problem:set("Something went wrong. The output has the details.")
                Logger.warn(`Failed to import {peek(name)}: {err}`)
            end
        end)
    end

    local function ShowResult(new_result: Result?)
        local old_model = peek(model)
        result:set(new_result)
        model:set(if new_result then CreateModel(peek(name), new_result.Specs, new_result.Material) else nil)
        if old_model then old_model:Destroy() end
    end

    local pieces_of: {[string]: {ModelImport.Piece}} = {} -- So that what was seen before is there at once
    local function Build(pause: ()->())
        local source = peek(imported)
        if not source then return end
        local shapes: ModelImport.Style = if PluginSettings.Get("ImportShapes") == "Blocks" then "Blocks" else "Wedges"
        local max_parts = math.round(GetNumber("ImportMaxParts", MIN_PARTS, MAX_PARTS))
        local size = GetNumber("ImportSize", MIN_SIZE, MAX_SIZE)
        local thickness = GetNumber("ImportThickness", MIN_THICKNESS, MAX_THICKNESS)
        local material = GetMaterial()
        local max_volume = Compilers:GetSelectedCompiler():GetMalleability(material.Name)
        if typeof(max_volume) ~= "number" then max_volume = math.huge end

        local pieces: {ModelImport.Piece}, count = {}, math.huge
        local wanted_pieces = max_parts
        for _ = 1, MAX_TRIES do
            local smallest_side = math.max(MIN_SIDE / size, MIN_SIDE_SHARE)
            local key = `{shapes} {wanted_pieces} {smallest_side}`
            local new_pieces = pieces_of[key]
            if not new_pieces then
                new_pieces = source.GetPieces(shapes, wanted_pieces, smallest_side, pause)
                pieces_of[key] = new_pieces
            end
            pause()
            local new_count, least_count = CutParts.CountAll(new_pieces, size, thickness, max_volume)
            if #new_pieces > 0 and new_count < count then pieces, count = new_pieces, new_count end
            if new_count <= max_parts or least_count > max_parts * HOPELESS_SHARE then break end
            wanted_pieces = math.max(math.floor(wanted_pieces * max_parts / new_count * 0.95), 1)
        end

        if #pieces == 0 then
            ShowResult(nil)
            error({ Problem = "Nothing is left of it like this. Try more parts or a larger size." })
        elseif count > MAX_PARTS then
            ShowResult(nil)
            error({ Problem = `Too large: this would take {count} parts, as {material.Name} can't have larger ones. Try thinner plates.` })
        end
        local specs, floating = GetPartSpecs(pieces, SIDES[peek(side)], size, thickness, max_volume, pause)
        local size_of_side = SIDES[peek(side)]:VectorToWorldSpace(Vector3.new(source.Size.x, source.Size.y, source.Size.z) * size)
        ShowResult({
            Specs = specs,
            Floating = floating,
            IsOverLimit = #specs > max_parts,
            Material = material,
            Size = Vector3.new(math.abs(size_of_side.X), math.abs(size_of_side.Y), math.abs(size_of_side.Z)),
        })
    end

    local change_id = 0
    local function OnChanged(seconds: number)
        if not peek(imported) then return end
        change_id += 1
        local id = change_id
        task.delay(seconds, function()
            if id == change_id and peek(imported) then Work("Building it", Build) end
        end)
    end
    for _, key in { "ImportMaxParts", "ImportSize", "ImportThickness", "ImportMaterial" } do
        scope:Observer(PluginSettings.Values[key]):onChange(function()
            OnChanged(TYPING_SECONDS)
        end)
    end
    scope:Observer(PluginSettings.Values.ImportShapes):onChange(function()
        OnChanged(0)
    end)
    scope:Observer(side):onChange(function()
        OnChanged(0)
    end)

    ----==== What the buttons do ====----
    local is_choosing = false
    local function ChooseFile()
        if is_choosing then return end -- There's one of those windows open already
        is_choosing = true
        local success, file: any = pcall(StudioService.PromptImportFileAsync, StudioService, FILE_TYPES)
        is_choosing = false
        if not success then
            problem:set("Studio couldn't open the file. The output has the details.")
            Logger.warn(`Failed to open a file: {file}`)
            return
        elseif not file then
            return -- Closed without choosing one
        end

        name:set((file.Name:gsub("%.%w+$", "")))
        imported:set(nil)
        ShowResult(nil)
        table.clear(pieces_of)
        Work("Reading the file", function(pause)
            local source = ModelImport(file.Name, file:GetBinaryContents(), pause)
            side:set(if source.IsZUp then SIDE_FOR_Z_UP else 1)
            imported:set(source)
            work:set("Building it")
            Build(pause)
        end)
    end

    local function Insert()
        local source = peek(result)
        if not source then return end
        Work("Inserting it", function(pause)
            local welds = FindWelds(source.Specs, pause)
            ExtractedUtil.HistoricEvent("ImportModel", "Import Model", function()
                local new_model = CreateModel(peek(name), source.Specs, source.Material, welds)
                local cframe, size = new_model:GetBoundingBox()
                local place = ExtractedUtil.GetInsertPoint(size.Magnitude * 1.5 + 10, size.Y / 2)
                new_model:PivotTo(new_model:GetPivot() + (place - cframe.Position))
                new_model.Parent = workspace
                Selection:Set({ new_model })
            end)
        end)
    end

    ----==== The view ====----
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

    local CONTROLS_HEIGHT = THEME.BUTTON_HEIGHT + THEME.HEADER_HEIGHT + THEME.SMALL_BUTTON_HEIGHT * 3 + THEME.ROW_HEIGHT * 4
        + THEME.LIST_PADDING * 8 + 12 + THEME.WINDOW_PADDING_Y

    local view = scope:New "Frame" {
        Name = "View",
        BackgroundColor3 = COLORS.ScrollBarBackground,
        ClipsDescendants = true,
        Size = UDim2.new(1, 0, 1, -CONTROLS_HEIGHT),
        [Children] = {
            scope:New "UIGradient" {
                Color = ColorSequence.new(Color3.fromRGB(110, 110, 120), Color3.new(1, 1, 1)),
                Rotation = 90,
            },
            light :: any,
            scope:ModelView { Model = model, SpaceBelow = CAPTION_Y + CAPTION_HEIGHT, KeepZoom = true },
            scope:CornerMarks {
                Color = COLORS.MainContrast,
                Outside = -VIEW_MARK_INSET,
                Length = VIEW_MARK_LENGTH,
                Transparency = 0.2,
            } :: any,
            scope:New "TextLabel" {
                Name = "Note",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.45),
                Size = UDim2.new(1, -50, 0, THEME.SMALL_TEXT_SIZE * 5),
                Visible = scope:Computed(function(use)
                    return use(model) == nil
                end),
                Text = scope:Computed(function(use)
                    return use(problem) or use(work) or "Rebuilds a 3D model from a file (.stl or .obj) out of parts"
                end),
                TextWrapped = true,
                TextSize = THEME.SMALL_TEXT_SIZE,
                TextColor3 = COLORS.DimmedText,
                FontFace = THEME.font_regular,
            },
            scope:New "TextLabel" {
                Name = "Hint",
                BackgroundTransparency = 1,
                Position = UDim2.fromOffset(CAPTION_X, CAPTION_Y),
                Size = UDim2.new(1, -CAPTION_X * 2, 0, THEME.SMALL_TEXT_SIZE * 6),
                Text = scope:Computed(function(use)
                    local current = use(result)
                    if not current then return "" end
                    local hints = {}
                    if current.IsOverLimit then
                        table.insert(hints, `It takes this many parts, as {current.Material.Name} can't have larger ones.`)
                    end
                    if current.Floating > 0 then
                        local floats = if current.Floating == 1 then "piece floats" else "pieces float"
                        table.insert(hints, `{current.Floating} {floats} beside the rest. More parts can fix that.`)
                    end
                    return table.concat(hints, " ")
                end),
                TextWrapped = true,
                TextSize = THEME.SMALL_TEXT_SIZE,
                TextColor3 = COLORS.MainContrast,
                FontFace = THEME.font_regular,
                TextStrokeColor3 = COLORS.ScrollBarBackground,
                TextStrokeTransparency = 0.4,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextYAlignment = Enum.TextYAlignment.Top,
            },
            scope:New "Frame" {
                Name = "Caption",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(0, 1),
                Position = UDim2.new(0, CAPTION_X, 1, -CAPTION_Y),
                Size = UDim2.new(1, -CAPTION_X * 2, 0, CAPTION_HEIGHT),
                [Children] = {
                    scope:New "TextLabel" {
                        Name = "ModelName",
                        BackgroundTransparency = 1,
                        Size = UDim2.new(1, 0, 0, NAME_HEIGHT),
                        Text = name,
                        FontFace = THEME.font_heading,
                        TextSize = NAME_HEIGHT,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                        TextColor3 = Color3.new(1, 1, 1),
                        TextStrokeColor3 = COLORS.ScrollBarBackground,
                        TextStrokeTransparency = 0.4,
                        TextXAlignment = Enum.TextXAlignment.Left,
                    } :: any,
                    scope:New "TextLabel" {
                        Name = "Detail",
                        BackgroundTransparency = 1,
                        AnchorPoint = Vector2.new(0, 1),
                        Position = UDim2.fromScale(0, 1),
                        Size = UDim2.new(1, 0, 0, THEME.SMALL_TEXT_SIZE),
                        Text = scope:Computed(function(use)
                            local current = use(result)
                            if not current then return "" end
                            if use(problem) then return use(problem) end
                            if use(work) then return `{use(work)}...` end
                            local size = current.Size
                            return `{#current.Specs} parts · {FormatNumber(size.X)} x {FormatNumber(size.Y)} x {FormatNumber(size.Z)} studs`
                        end),
                        FontFace = THEME.font_regular,
                        TextScaled = true,
                        TextColor3 = scope:Computed(function(use)
                            return use(if use(work) or use(problem) then COLORS.MainContrast else COLORS.DimmedText)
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

    ----==== What can be chosen ====----
    local function GetLayoutInRow(index: number): {[string]: any}
        return {
            Position = UDim2.new(0.5 * index, THEME.LIST_PADDING / 2 * index, 0, 0),
            Size = UDim2.new(0.5, -THEME.LIST_PADDING / 2, 1, 0),
        }
    end
    local function ButtonRow(height: number, layout_order: number, buttons: Fusion.Child): Fusion.Child
        return scope:New "Frame" {
            Name = "ButtonRow",
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, height),
            LayoutOrder = layout_order,
            [Children] = buttons,
        }
    end

    local function SettingBox(key: string, layout_order: number): Fusion.Child
        local value = PluginSettings.Values[key]
        local box = scope:TextBox {
            Text = value,
            PlaceholderText = PluginSettings.Info[key].Default,
            onTextChange = function(text: string)
                value:set(text)
            end,
            Layout = { LayoutOrder = layout_order },
            Label = { Text = PluginSettings.Info[key].Name },
        }
        if PluginSettings.Info[key].Type == "Resource" then
            UITemplates.ConnectBoxToAutocomplete((box :: any):FindFirstChildOfClass("TextBox"), AllParts:GetBasePartList())
        end
        return box
    end

    local shapes = PluginSettings.Values.ImportShapes
    local size_setting = PluginSettings.Values.ImportSize
    local has_file = scope:Computed(function(use)
        return use(imported) ~= nil
    end)

    local controls = scope:New "Frame" {
        Name = "Controls",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, CONTROLS_HEIGHT),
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
                scope:Computed(function(use, scope: typeof(scope)): Fusion.Child
                    return scope:Button {
                        Label = "Choose File",
                        Primary = not use(has_file), -- It's the first thing to do
                        Layout = GetLayoutInRow(0),
                        OnPressed = ChooseFile,
                    }
                end) :: any,
                scope:Button {
                    Label = "Insert",
                    Primary = true,
                    Disabled = scope:Computed(function(use)
                        return use(result) == nil or use(work) ~= nil
                    end),
                    Layout = GetLayoutInRow(1),
                    OnPressed = Insert,
                },
            }),
            scope:SectionHeader {
                Text = "Shapes",
                Detail = scope:Computed(function(use)
                    return if use(shapes) == "Blocks" then "solid, with steps" else "thin plates, hollow inside"
                end),
                LayoutOrder = 2,
            },
            ButtonRow(THEME.SMALL_BUTTON_HEIGHT, 3, scope:Computed(function(use, scope: typeof(scope)): Fusion.Child
                local buttons = {}
                for i, option in PluginSettings.Info.ImportShapes.Options :: {string} do
                    buttons[i] = scope:Button {
                        Label = option,
                        Small = true,
                        Primary = use(shapes) == option,
                        Layout = GetLayoutInRow(i - 1),
                        OnPressed = function()
                            shapes:set(option)
                        end,
                    }
                end
                return buttons :: any
            end)),
            SettingBox("ImportMaxParts", 4),
            SettingBox("ImportSize", 5),
            scope:Slider {
                Label = scope:Computed(function(use)
                    use(size_setting)
                    local scale = GetNumber("ImportSize", MIN_SIZE, MAX_SIZE) / (tonumber(PluginSettings.Info.ImportSize.Default) :: number)
                    return `Scale x{(string.format("%.2f", scale):gsub("%.?0+$", ""))}`
                end),
                Value = scope:Computed(function(use)
                    use(size_setting)
                    return GetSliderPlace(GetNumber("ImportSize", MIN_SIZE, MAX_SIZE))
                end),
                OnMoved = function(place: number)
                    local new_size = tostring(GetSliderSize(place))
                    if peek(size_setting) ~= new_size then size_setting:set(new_size) end
                end,
                LayoutOrder = 6,
            },
            SettingBox("ImportThickness", 7),
            SettingBox("ImportMaterial", 8),
            scope:Button {
                Label = "Tip Over",
                Small = true,
                Disabled = scope:Computed(function(use)
                    return not use(has_file)
                end),
                Layout = { LayoutOrder = 9 },
                OnPressed = function()
                    side:set(peek(side) % #SIDES + 1)
                end,
            },
        },
    }

    return { view, controls } :: any
end

return ImportModelPage
