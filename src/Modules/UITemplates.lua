local plugin = _G.plugin
local TweenService = game:GetService("TweenService")

local AllParts = require(script.Parent.AllParts)
local Button = require(script.Parent.Parent.Components.Button)
local InfoConstants = require(script.Parent.Settings)
local ExtractedUtil = require(script.Parent.ExtractedUtil)
local CustomMaterials = require(script.Parent.CustomMaterials)
local Logger = require(script.Parent.Logger)
local PluginSettings = require(script.Parent.PluginSettings)
local SpawnPart = require(script.Parent.SpawnPart)
local Fusion = require(script.Parent.Parent.Packages.fusion)
local Settings = require(script.Parent.Settings)
local THEME = require(script.Parent.Parent.Theme)

local scope = Fusion.scoped(Fusion)

local UITemplates = {}

-- TODO: This needs to be integrated into a real settings manager when I get around to that.
UITemplates.ScrollingText = plugin:GetSetting("ScrollingText") or true

-- MARK: Color Sync
-- Read from the theme every time, so a color that was changed in the settings is used right away
local Colors = setmetatable({}, {
	__index = function(_, name: string)
		return Fusion.peek((THEME.COLORS :: any)[name])
	end,
}) :: any

local UIElements = {
    Temporary = {},

    Frames = {},
    ContrastFrames = {},
    Labels = {},
    ContrastLabels = {},
    Boxes = {},
    Scrolls = {},
    Rows = {},
    TextButtons = {},
    InsetButtons = {},
    ColoredObjects = {},
    FloatingLabels = {},
} :: {[string]: {any}}

--- Lets go of these elements and everything in them, before they are destroyed. Otherwise the lists would
--- grow with every selection.
function UITemplates.Forget(elements: {Instance})
	local is_forgotten = {}
	for _, element in elements do
		is_forgotten[element] = true
		for _, descendant in element:GetDescendants() do
			is_forgotten[descendant] = true
		end
	end
	if next(is_forgotten) == nil then return end

	for element in is_forgotten do
		local temporary = UIElements.Temporary[element]
		if not temporary then continue end
		for _, item in temporary do
			if typeof(item) == "RBXScriptConnection" then
				item:Disconnect()
			else
				pcall(task.cancel, item) -- What makes a long text scroll, which would go on forever
			end
		end
		UIElements.Temporary[element] = nil
	end

	for name, list in UIElements do
		if name == "Temporary" then continue end -- Not a list
		local kept_count = 0
		for i = 1, #list do
			local element = list[i]
			list[i] = nil
			if is_forgotten[element] then continue end
			kept_count += 1
			list[kept_count] = element
		end
	end
end

function UITemplates.SyncColors(UIs: typeof(UIElements)?)
	if not UIs then
		Logger.print("UPDATING UI COLORS...")
		UIs = UIElements
	end

	for _, Object in (UIs.ColoredObjects or {}) do
		Object.Color = Colors.MainContrast
	end

	for _, Frame in (UIs.Frames or {}) do
		Frame.BackgroundColor3 = Colors.MainBackground
		Frame.BorderColor3 = Colors.Border
	end

	for _, ContrastFrame in (UIs.ContrastFrames or {}) do
		ContrastFrame.BackgroundColor3 = Colors.MainContrast
		ContrastFrame.BorderColor3 = Colors.Border
	end

	for _, TextButton in (UIs.TextButtons or {}) do
		TextButton.BackgroundColor3 = Colors.Button
		TextButton.BorderColor3 = Colors.Border
		TextButton.TextColor3 = Colors.MainText

		if UIElements.Temporary[TextButton] then continue end

		UIElements.Temporary[TextButton] = {}
		TextButton.Destroying:Once(function()
			UIElements.Temporary[TextButton] = nil
		end)

		UIElements.Temporary[TextButton]["MouseEnter"] = TextButton.MouseEnter:Connect(function()
			TweenService:Create(TextButton, TweenInfo.new(0.05), { BackgroundColor3 = Colors.ButtonHover } ):Play()
		end)

		UIElements.Temporary[TextButton]["MouseLeave"] = TextButton.MouseLeave:Connect(function()
			TweenService:Create(TextButton, TweenInfo.new(0.1), { BackgroundColor3 = Colors.Button } ):Play()
		end)

		UIElements.Temporary[TextButton]["Activated"] = TextButton.Activated:Connect(function()
			TextButton.BackgroundColor3 = Colors.MainButton
			TextButton.TextColor3 = Colors.ButtonText
			TweenService:Create(TextButton, TweenInfo.new(0.5, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out), { BackgroundColor3 = Colors.ButtonHover, TextColor3 = Colors.MainText } ):Play()
		end)

	end

	for _, Scroll in (UIs.Scrolls or {}) do
		Scroll.BackgroundColor3 = Colors.ScrollBarBackground
		Scroll.BorderColor3 = Colors.Border
		Scroll.ScrollBarImageColor3 = Colors.ScrollBar
		Scroll.ScrollBarImageTransparency = 0
		Scroll.TopImage = "rbxassetid://7058754954"
		Scroll.BottomImage = "rbxassetid://7058754954"
		Scroll.MidImage = "rbxassetid://7058754954"
	end

	-- Entries of a list, which only have a background while the mouse is over them
	for _, Row in (UIs.Rows or {}) do
		Row.BackgroundColor3 = Colors.ButtonHover
	end

	for _, InsetButton in (UIElements.InsetButtons or {}) do
		InsetButton.PrimaryColor3 = Colors.MainContrast
	end

	for _, Box in (UIs.Boxes or {}) do
		Box.BackgroundColor3 = Colors.InputFieldBackground
		Box.BorderColor3 = Colors.Border
		Box.TextColor3 = Colors.MainText
		Box.PlaceholderColor3 = Colors.DimmedText
	end

	for _, Label in (UIs.Labels or {}) do
		Label.BackgroundColor3 = Colors.MainBackground
		Label.BorderColor3 = Colors.Border
		Label.TextColor3 = Colors.MainText

		if UIElements.Temporary[Label] and UIElements.Temporary[Label]["SizeChanged"] then continue end

		UIElements.Temporary[Label] = {}

		local OriginalText = Label.Text

		UIElements.Temporary[Label]["SizeChanged"] = Label:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			if UITemplates.ScrollingText and Label.TextBounds.X >= Label.AbsoluteSize.X and not UIElements.Temporary[Label]["TextAnimator"] then
				UIElements.Temporary[Label]["TextAnimator"] = coroutine.create(function()
					local TextCopy = OriginalText .. "      "
					local tick = 1
					while true do
						if tick == 1 then task.wait(1) end
						Label.Text = TextCopy:sub(tick) .. TextCopy:sub(1, tick)
						tick = (tick + 1) <= #TextCopy + 1 and (tick + 1) or 1
						task.wait(0.2)
					end
				end)
				coroutine.resume(UIElements.Temporary[Label]["TextAnimator"])
			elseif UIElements.Temporary[Label]["TextAnimator"] then
				pcall(function() coroutine.close(UIElements.Temporary[Label]["TextAnimator"]) end)
				UIElements.Temporary[Label]["TextAnimator"] = nil
				Label.Text = OriginalText
			else
				Label.Text = OriginalText
			end
		end)
	end

	for _, ContrastLabel in (UIs.ContrastLabels or {}) do
		ContrastLabel.BackgroundColor3 = Colors.MainBackground
		ContrastLabel.BorderColor3 = Colors.Border
		ContrastLabel.TextColor3 = Colors.MainContrast

		if UIElements.Temporary[ContrastLabel] and UIElements.Temporary[ContrastLabel]["SizeChanged"] then continue end

		UIElements.Temporary[ContrastLabel] = {}

		local OriginalText = ContrastLabel.Text

		UIElements.Temporary[ContrastLabel]["SizeChanged"] = ContrastLabel:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			if UITemplates.ScrollingText and ContrastLabel.TextBounds.X >= ContrastLabel.AbsoluteSize.X and not UIElements.Temporary[ContrastLabel]["TextAnimator"] then
				UIElements.Temporary[ContrastLabel]["TextAnimator"] = coroutine.create(function()
					local TextCopy = OriginalText .. "      "
					local tick = 1
					while true do
						if tick == 1 then task.wait(1) end
						ContrastLabel.Text = TextCopy:sub(tick) .. TextCopy:sub(1, tick)
						tick = (tick + 1) <= #TextCopy + 1 and (tick + 1) or 1
						task.wait(0.2)
					end
				end)
				coroutine.resume(UIElements.Temporary[ContrastLabel]["TextAnimator"])
			elseif UIElements.Temporary[ContrastLabel]["TextAnimator"] then
				pcall(function() coroutine.close(UIElements.Temporary[ContrastLabel]["TextAnimator"]) end)
				UIElements.Temporary[ContrastLabel]["TextAnimator"] = nil
				ContrastLabel.Text = OriginalText
			else
				ContrastLabel.Text = OriginalText
			end
		end)
	end

	for _, FloatingLabel in (UIs.FloatingLabels or {}) do
		FloatingLabel.BackgroundColor3 = Colors.MainBackground
		FloatingLabel.TextStrokeColor3 = Colors.MainBackground
		FloatingLabel.BorderColor3 = Colors.Border
		FloatingLabel.TextColor3 = Colors.MainContrast
	end
end

-- Repaint when a color is changed in the settings. Only once for several, as a reset changes them all.
local repaint_waiting = false
for _, color in THEME.COLORS :: any do
	scope:Observer(color):onChange(function()
		if repaint_waiting then return end
		repaint_waiting = true
		task.defer(function()
			repaint_waiting = false
			UITemplates.SyncColors(UIElements)
		end)
	end)
end

-- MARK: Templates
-- TextScaled fills the whole height, this keeps it from getting larger than the rest of the text
local function LimitTextSize(object: GuiObject, size: number)
	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = size
	constraint.Parent = object
end

local function PadText(object: GuiObject)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 4)
	padding.Parent = object
end

-- Should not be used for new work, instead use scope:TextBox {}
function UITemplates.UITemplatesCreateTextBox(Settings: {[string]: any})
	if not Settings then warn("[MB:E:E:E] TEXTBOX MISSING SETTINGS.") return nil :: any end
	--if not Settings.Parent then warn("[MB:E:E:E] TEXTBOX MISSING PARENT PROPERTY") return end

	local Holder = Instance.new("Frame")
	Holder.BackgroundTransparency = 1
	Holder.Size = Settings.HolderSize or UDim2.new(1, 0, 0, THEME.ROW_HEIGHT)
	Holder.Position = Settings.HolderPosition or UDim2.new()
	Holder.AnchorPoint = Settings.HolderAnchorPoint or Vector2.new()
	Holder.LayoutOrder = Settings.LayoutOrder or 1
	Holder.Visible = if Settings.HolderVisible ~= nil then Settings.HolderVisible else true
	Holder.Name = Settings.Name or "Holder"
	Holder.ZIndex = Settings.HolderZIndex or 1

	local Label = Instance.new("TextLabel")
	Label.BackgroundTransparency = 1
	Label.BorderSizePixel = 0
	Label.Size = Settings.LabelSize or UDim2.new(0.5, -4, 1, 0)
	Label.Position = Settings.LabelPosition or UDim2.new()
	Label.Text = Settings.LabelText or "Label"
	Label.FontFace = Fusion.peek(THEME.font_regular)
	Label.TextXAlignment = Enum.TextXAlignment.Left
	Label.AnchorPoint = Settings.LabelAnchorPoint or Vector2.new()
	Label.TextSize = Settings.LabelTextSize or THEME.TEXT_SIZE
	Label.TextScaled = if Settings.LabelTextScaled ~= nil then Settings.LabelTextScaled else false
	Label.ClipsDescendants = if Settings.LabelClipsDescendants ~= nil then Settings.LabelClipsDescendants else true

	local Box = Instance.new("TextBox")
	Box.BorderSizePixel = 1
	Box.Size = Settings.BoxSize or UDim2.new(0.5, -1, 1, -2) -- The border is around it
	Box.Position = Settings.BoxPosition or UDim2.new(0.5, 0, 0, 1)
	Box.Text = Settings.BoxText or ''
	Box.PlaceholderText = Settings.BoxPlaceholderText or "Value"
	Box.TextXAlignment = Enum.TextXAlignment.Left
	Box.AnchorPoint = Settings.BoxAnchorPoint or Vector2.new()
	Box.TextScaled = Settings.BoxTextScaled ~= nil or true
	Box.TextEditable = true
	Box.FontFace = Fusion.peek(THEME.font_light)
	Box.ClearTextOnFocus = if Settings.ClearTextOnFocus ~= nil then Settings.ClearTextOnFocus else false
	Box.ClipsDescendants = Settings.BoxClipsDescendants
	LimitTextSize(Box, THEME.TEXT_SIZE)
	PadText(Box)

	table.insert(Settings.LabelUIElement and UIElements[Settings.LabelUIElement] or UIElements.Labels, Label)
	table.insert(UIElements.Boxes, Box)

	Box.Parent = Holder
	Label.Parent = Holder

	Holder.Parent = Settings.Parent or nil

	return {Holder = Holder, Label = Label, Box = Box}
end

type ObjectButtonSettings = {
	Part: BasePart,
	Deletable: boolean,
	Parent: Instance,
}
function UITemplates.CreateObjectButton(button_settings: ObjectButtonSettings)
	if not button_settings then Logger.error(`OBJECTBUTTON SETTINGS MISSING`) end
	if not button_settings.Part then Logger.error(`OBJECTBUTTON PART MISSING`) end

	local ResultHolder = Instance.new("TextButton")
	ResultHolder.BorderSizePixel = 0
	ResultHolder.BackgroundTransparency = 1
	ResultHolder.Size = UDim2.new(1, 0, 0, 20)
	ResultHolder.AnchorPoint = Vector2.new(0, 0)
	ResultHolder.Position = UDim2.new(0, 0, 0.5, 0)
	ResultHolder.Text = ""
	ResultHolder.AutoButtonColor = false
	ResultHolder.Name = button_settings.Part.Name
	ResultHolder.Parent = button_settings.Parent
	table.insert(UIElements.Rows, ResultHolder)

	ResultHolder.MouseEnter:Connect(function()
		TweenService:Create(ResultHolder, TweenInfo.new(0.05), { BackgroundTransparency = 0 } ):Play()
	end)
	ResultHolder.MouseLeave:Connect(function()
		TweenService:Create(ResultHolder, TweenInfo.new(0.1), { BackgroundTransparency = 1 } ):Play()
	end)

	local Image = button_settings.Part:FindFirstChildWhichIsA("Texture") or button_settings.Part:FindFirstChildWhichIsA("Decal")
	local Icon = Instance.new("ImageLabel")
	Icon.BorderSizePixel = 0
	Icon.Size = UDim2.new(0, 12, 0, 12)
	Icon.AnchorPoint = Vector2.new(0, 0.5)
	Icon.Position = UDim2.new(0, 5, 0.5, 0)
	Icon.BackgroundColor3 = button_settings.Part.Color
	Icon.Image = Image and Image.Texture or InfoConstants.MaterialDecals[tostring(button_settings.Part.Material.Name)] or ''
	Icon.ImageColor3 = Image and Image.Color3 or Color3.new(1, 1, 1)
	Icon.ImageTransparency = Image and Image.Transparency or InfoConstants.MaterialDecals[tostring(button_settings.Part.Material.Name)] and 0.25 or 1
	Icon.Parent = ResultHolder

	-- Without this, dark parts can't be seen on the background
	local IconOutline = Instance.new("UIStroke")
	IconOutline.Color = Color3.new(1, 1, 1)
	IconOutline.Transparency = 0.7
	IconOutline.Parent = Icon

	local ResultLabel = Instance.new("TextLabel")
	ResultLabel.BackgroundTransparency = 1
	ResultLabel.BorderSizePixel = 0
	ResultLabel.Size = UDim2.new(1, 0, 1, 0)
	ResultLabel.Position = UDim2.new(0, 25, 0, 0)
	ResultLabel.Text = button_settings.Part.Name
	ResultLabel.FontFace = Fusion.peek(THEME.font_regular)
	ResultLabel.TextXAlignment = Enum.TextXAlignment.Left
	ResultLabel.TextSize = THEME.SMALL_TEXT_SIZE
	ResultLabel.Parent = ResultHolder
	table.insert(UIElements.Labels, ResultLabel)

	ResultHolder.Activated:Connect(function()
		SpawnPart(button_settings.Part)
	end)

	UITemplates.SyncColors({Rows = {ResultHolder}, Labels = {ResultLabel}})

	if button_settings.Deletable then
		local button_scope = scope:innerScope()
		Button(button_scope, {
			Label = "Delete",
			Small = true,
			Parent = ResultHolder,
			Layout = {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -12, 0.5, 0),
				Size = UDim2.new(0, 56, 1, -2),
			},
			OnPressed = function()
				CustomMaterials.Remove(button_settings.Part.Name)
				button_settings.Part:Destroy()
				ResultHolder:Destroy()
				Fusion.doCleanup(button_scope)
			end,
		})
	end

	local part_data = AllParts:GetData(button_settings.Part.Name)
	local craftable = part_data
		and part_data.ClassType ~= "Unused"
		and (
			part_data.Craftable
			or table.find(Settings.SearchCategories.resources, part_data.ClassName) ~= nil
		)
	if part_data and not (craftable and part_data.Spawnable) then
		
		local function GetWarning()
			-- Craftable and not spawnable
			if craftable then
				return Color3.fromRGB(80, 140, 255), "This part can't be spawned in testing zone"

			-- Spawnable and not craftable
			elseif part_data.Spawnable then
				return Color3.new(1, 0.5, 0), "This part can only be spawned in the testing zone"

			-- Not craftable or spawnable
			else
				return Color3.new(1, 0, 0), "This part can't exist ingame"
			end
		end
		local warning_color, warning_message = GetWarning()
		
		local warning_image = Instance.new("ImageLabel")
		warning_image.Image = "rbxassetid://18576886056"
		warning_image.ImageColor3 = warning_color
		warning_image.AnchorPoint = Vector2.new(1, 0.5)
		warning_image.Position = UDim2.new(1, -12, 0.5, 0)
		warning_image.Size = UDim2.fromOffset(16, 16)
		warning_image.BackgroundTransparency = 1
		scope:Hydrate(warning_image) {
			Visible = scope:Computed(function(use)
				return not use(PluginSettings.Values.HidePartWarnings)
			end),
		}
		warning_image.Parent = ResultHolder
	end
end

function UITemplates.ConnectBoxToAutocomplete(Box : TextBox, List : table)

	local FoundMatchEvent = Instance.new("BindableEvent")
	FoundMatchEvent.Name = Box.Name .. "AutocompleteEvent"

	local BestMatchLabel, Match

	Box.Focused:Connect(function()
		BestMatchLabel = Instance.new("TextLabel")
		BestMatchLabel.BorderSizePixel = 1
		BestMatchLabel.TextTransparency = 0.25
		BestMatchLabel.BackgroundTransparency = 1
		BestMatchLabel.Size = UDim2.new(1, 0, 1, 0)
		BestMatchLabel.Text = ''
		BestMatchLabel.FontFace = Fusion.peek(THEME.font_light)
		BestMatchLabel.TextXAlignment = Enum.TextXAlignment.Left
		BestMatchLabel.TextScaled = true
		LimitTextSize(BestMatchLabel, THEME.TEXT_SIZE)
		BestMatchLabel.Visible = false
		BestMatchLabel.Active = false
		BestMatchLabel.ZIndex = Box.ZIndex + 1
		BestMatchLabel.Name = "AutocompleteLabel"
		UITemplates.SyncColors({ContrastLabels = {BestMatchLabel}})
		BestMatchLabel.Parent = Box
		table.insert(UIElements.ContrastLabels, BestMatchLabel)
	end)

	Box:GetPropertyChangedSignal("Text"):Connect(function()
		task.wait()
		if not BestMatchLabel then return end

		if Box.Text == "" then
			BestMatchLabel.Visible = false
			FoundMatchEvent:Fire({})
			return
		end

		if Match and Box.Text:sub(#Box.Text, #Box.Text) == "	" then
			FoundMatchEvent:Fire(List)
			Box:ReleaseFocus(true)
			return
		end

		local Matched = ExtractedUtil.MatchQueryToList(Box.Text, List)
		FoundMatchEvent:Fire(Matched)

		if tostring(Matched[1]):lower() == Box.Text:lower() or #Matched == 1 then
			local MatchStart, _ = string.find(tostring(Matched[1]):lower(), Box.Text:lower())

			local FinalString = ""
			for i, Character in tostring(Matched[1]):sub(MatchStart, #tostring(Matched[1])):split("") do
				if Box.Text:split("")[i] then
					FinalString ..= Box.Text:split("")[i]
				else
					FinalString ..= Character
				end
			end

			BestMatchLabel.Text = FinalString
			BestMatchLabel.Visible = true
			Match = Matched[1]
		else
			BestMatchLabel.Visible = false
			Match = nil
		end
	end)

	Box.FocusLost:Connect(function(EnterPressed)
		if EnterPressed and Match then
			Box.Text = tostring(Match)
			--FoundMatchEvent:Fire(List)
		end
		BestMatchLabel:Destroy()
		BestMatchLabel = nil
		Match = nil
	end)

	return FoundMatchEvent

end

local TipBoxVisible = false
--- Shows a list to pick from while the mouse is over `Gui`. The list can also be a function that returns it.
function UITemplates.CreateTipBoxes(Gui, Table)
	local Temporary = {}
	local HoverGui, HoverList = false, false

	local function TryRemoveTipBoxes()
		if HoverGui or HoverList then return end
		if not Temporary.Container then return end
		TipBoxVisible = false
		local ToRemove = Temporary; Temporary = {}

		local FadeOut = TweenService:Create(ToRemove.Container, TweenInfo.new(0.125, Enum.EasingStyle.Quint, Enum.EasingDirection.In), { Size = UDim2.fromOffset(Gui.AbsoluteSize.X, 0) } )
		FadeOut.Completed:Connect(function()
			for _, v in ToRemove do
				if not v then continue end
				v:Destroy()
			end
		end)
		FadeOut:Play()
	end

	Gui.MouseEnter:Connect(function()
		HoverGui = true

		if Temporary['Container'] then return end
		if TipBoxVisible then return end
		TipBoxVisible = true

		local OptionsContainer = Instance.new('ScrollingFrame')
		OptionsContainer.Position = UDim2.fromOffset(Gui.AbsolutePosition.X, Gui.AbsolutePosition.Y + Gui.AbsoluteSize.Y)
		OptionsContainer.Size = UDim2.fromOffset(Gui.AbsoluteSize.X, 0)
		OptionsContainer.ScrollBarThickness = 0

		OptionsContainer.MouseEnter:Connect(function()
			HoverList = true
		end)

		OptionsContainer.MouseLeave:Connect(function()
			HoverList = false
			TryRemoveTipBoxes()
		end)

		local OptionsList = Instance.new('UIListLayout')
		OptionsList.FillDirection = Enum.FillDirection.Vertical
		OptionsList.SortOrder = Enum.SortOrder.Name

		Temporary['Container'] = OptionsContainer; table.insert(Temporary, OptionsList)

		local Count = 0
		for _, v in if type(Table) == "function" then Table() else Table do
			local TipBox = Instance.new("TextButton")
			TipBox.BorderSizePixel = 1
			TipBox.Size = UDim2.new(1, 0, 0, Gui.AbsoluteSize.Y)
			TipBox.Text = typeof(v) == 'string' and v or tostring(v)
			TipBox.FontFace = Fusion.peek(THEME.font_light)
			TipBox.TextXAlignment = Enum.TextXAlignment.Left
			TipBox.AutoButtonColor = false
			TipBox.TextScaled = true
			LimitTextSize(TipBox, THEME.TEXT_SIZE)
			PadText(TipBox)
			TipBox.ZIndex = 10
			TipBox.Name = typeof(v) == 'string' and v or tostring(v)
			UITemplates.SyncColors({TextButtons = {TipBox}})

			TipBox.Activated:Connect(function()
				Gui.Text = TipBox.Text
			end)

			TipBox.Parent = OptionsContainer

			table.insert(Temporary, TipBox)
			Count += 1
		end

		UITemplates.SyncColors({Scrolls = {OptionsContainer}})

		OptionsList.Parent = OptionsContainer
		OptionsContainer.Parent = Gui:FindFirstAncestorOfClass("DockWidgetPluginGui")

		local ContainerYSize = Gui:FindFirstAncestorOfClass("DockWidgetPluginGui").AbsoluteSize.Y - (Gui.AbsolutePosition.Y + Gui.AbsoluteSize.Y) - 20
		if ContainerYSize < 60 then
			OptionsContainer.AnchorPoint = Vector2.new(0, 1)
			OptionsContainer.Position = UDim2.fromOffset(Gui.AbsolutePosition.X, Gui.AbsolutePosition.Y)
			TweenService:Create(OptionsContainer, TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(Gui.AbsoluteSize.X, math.clamp(Gui.AbsoluteSize.Y * Count, 0, (Gui:FindFirstAncestorOfClass("DockWidgetPluginGui").AbsoluteSize.Y - (Gui:FindFirstAncestorOfClass("DockWidgetPluginGui").AbsoluteSize.Y - Gui.AbsolutePosition.Y) - 40))) } ):Play()
		else
			TweenService:Create(OptionsContainer, TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(Gui.AbsoluteSize.X, math.clamp(Gui.AbsoluteSize.Y * Count, 0, ContainerYSize)) } ):Play()
		end
		OptionsContainer.CanvasSize = UDim2.fromOffset(Gui.AbsoluteSize.X, Gui.AbsoluteSize.Y * Count)
	end)

	Gui.MouseLeave:Connect(function()
		HoverGui = false
		TryRemoveTipBoxes()
	end)

	Gui:GetPropertyChangedSignal('Parent'):Connect(function()
		if Gui.Parent or Gui.Parent ~= nil then return end
		HoverGui = false
		HoverList = false
		TryRemoveTipBoxes()
	end)
end

return {
	UITemplates = UITemplates, 
	UIElements = UIElements, 
	Colors = Colors
}