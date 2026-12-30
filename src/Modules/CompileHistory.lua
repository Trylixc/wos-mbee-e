--[[
	Everything that was compiled in this place. It's kept in the place itself, as one folder for each
	compile, so it's there wherever the place is opened. The name of the folder is the name in the list.
	It isn't in the plugin's settings, since those are one file for all places, which is written as a
	whole every time.
]]
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local Selection = game:GetService("Selection")
local ServerStorage = game:GetService("ServerStorage")

local Compilers = require(script.Parent.Compilers)
local CreateThrottled = require(script.Parent.CreateThrottled)
local ExtractedUtil = require(script.Parent.ExtractedUtil)
local Logger = require(script.Parent.Logger)
local OutputCode = require(script.Parent.OutputCode)
local PluginSettings = require(script.Parent.PluginSettings)
local Fusion = require(script.Parent.Parent.Packages.fusion)

local peek = Fusion.peek

local FOLDER_NAME = "MBEEE Compile History"
local CODE_NAME = "Code" -- Followed by a number, as long code is in more than one value
local TIME = "Time" -- In seconds since 1970
local PARTS = "Parts"
local LENGTH = "Length"
local COMPILER = "Compiler"

-- An undo tells about itself this many seconds after what it took away is gone, at most
local UNDO_SECONDS = 0.5

export type Entry = Folder

local scope = Fusion.scoped(Fusion)

local CompileHistory = {
	Entries = scope:Value({} :: {Entry}), -- The newest first
	LastAdded = scope:Value(nil :: Entry?),
}

local watched_folder: Folder? = nil
local folder_connections: {RBXScriptConnection} = {}
local name_connections: {[Entry]: RBXScriptConnection} = {}
local gone: {[Instance]: {Since: number, Parent: Instance}} = {}

function CompileHistory.GetTime(entry: Entry): number
	return entry:GetAttribute(TIME) :: number? or 0
end

function CompileHistory.GetPartCount(entry: Entry): number
	return entry:GetAttribute(PARTS) :: number? or 0
end

function CompileHistory.GetLength(entry: Entry): number
	return entry:GetAttribute(LENGTH) :: number? or 0
end

local Refresh

-- Remembers what is gone from the history for a moment, see OnUndo below
local function OnGone(instance: Instance, parent: Instance)
	for other, info in gone do
		if os.clock() - info.Since > UNDO_SECONDS then
			gone[other] = nil
		end
	end
	gone[instance] = { Since = os.clock(), Parent = parent }
end

local function WatchFolder(folder: Folder?)
	if folder == watched_folder then return end
	watched_folder = folder
	for _, connection in folder_connections do
		connection:Disconnect()
	end
	table.clear(folder_connections)
	if not folder then return end
	table.insert(folder_connections, folder.ChildAdded:Connect(Refresh))
	table.insert(folder_connections, folder.ChildRemoved:Connect(function(child: Instance)
		OnGone(child, folder)
		Refresh()
	end))
end

function Refresh()
	local folder = ServerStorage:FindFirstChild(FOLDER_NAME) :: Folder?
	WatchFolder(folder)

	local entries: {Entry} = {}
	local is_entry = {}
	for _, child in if folder then folder:GetChildren() else {} do
		if child:GetAttribute(TIME) == nil then continue end
		local entry = child :: Entry
		is_entry[entry] = true
		table.insert(entries, entry)
		if not name_connections[entry] then
			name_connections[entry] = entry:GetPropertyChangedSignal("Name"):Connect(function()
				CompileHistory.Entries:set(table.clone(peek(CompileHistory.Entries)))
			end)
		end
	end
	for entry, connection in name_connections do
		if is_entry[entry] then continue end
		connection:Disconnect()
		name_connections[entry] = nil
	end
	table.sort(entries, function(a, b)
		return CompileHistory.GetTime(a) > CompileHistory.GetTime(b)
	end)
	CompileHistory.Entries:set(entries)
end

local RefreshSoon = CreateThrottled(0, 1, Refresh)
ServerStorage.ChildAdded:Connect(function(child: Instance)
	if child.Name == FOLDER_NAME then
		RefreshSoon()
	end
end)
ServerStorage.ChildRemoved:Connect(function(child: Instance)
	if child.Name == FOLDER_NAME then
		OnGone(child, ServerStorage)
		RefreshSoon()
	end
end)

-- Undoing something that was done after a compile can take the compile out of the history as well, and
-- having it then is what the history is for. So what an undo takes away is put back. What the user
-- deletes isn't, as that doesn't happen by an undo.
ChangeHistoryService.OnUndo:Connect(function()
	task.delay(0, function() -- By then it's known what is gone
		for instance, info in table.clone(gone) do
			if os.clock() - info.Since > UNDO_SECONDS or instance.Parent ~= nil then continue end
			pcall(function() -- It can't be put back if it was destroyed
				instance.Parent = info.Parent
			end)
		end
		table.clear(gone)
		Refresh()
	end)
end)

local function GetOrCreateFolder(): Folder
	local folder = ServerStorage:FindFirstChild(FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ServerStorage
	end
	return folder :: Folder
end

--- What to call a build: the name of the model that all of its parts are in, or else how many parts it has
function CompileHistory.GetBuildName(parts: {BasePart}): string
	local selected = Selection:Get()
	if #selected == 1 then
		return selected[1].Name
	end

	local model = if parts[1] then parts[1]:FindFirstAncestorWhichIsA("Model") else nil
	while model and model ~= workspace do
		local has_all = true
		for _, part in parts do
			if not part:IsDescendantOf(model) then
				has_all = false
				break
			end
		end
		if has_all then
			return model.Name
		end
		model = model:FindFirstAncestorWhichIsA("Model")
	end
	return `{#parts} part{if #parts == 1 then "" else "s"}`
end

--- How many compiles are kept. The oldest ones make room for new ones.
local function GetMaxCount(): number
	local count = tonumber(PluginSettings.Get("CompileHistorySize"))
	return count or tonumber(PluginSettings.Info.CompileHistorySize.Default) :: number
end

function CompileHistory.Add(build: {Name: string, Code: string, PartCount: number, Compiler: string})
	local max_count = GetMaxCount()
	if max_count < 1 then return end

	local entry = Instance.new("Folder")
	entry.Name = build.Name
	entry:SetAttribute(TIME, DateTime.now().UnixTimestampMillis / 1000)
	entry:SetAttribute(PARTS, build.PartCount)
	entry:SetAttribute(LENGTH, #build.Code)
	entry:SetAttribute(COMPILER, build.Compiler)
	for i, piece in OutputCode.Split(build.Code) do
		-- Not a script, or Studio would list the mistakes in it, as it isn't Lua
		local value = Instance.new("StringValue")
		value.Name = CODE_NAME .. i
		value.Value = piece
		value.Parent = entry
	end
	entry.Parent = GetOrCreateFolder()

	Refresh()
	local entries = peek(CompileHistory.Entries)
	for i = #entries, max_count + 1, -1 do
		entries[i].Parent = nil
	end
	Refresh()
	CompileHistory.LastAdded:set(entry)
end

function CompileHistory.GetCode(entry: Entry): string
	local pieces = {}
	while true do
		local value = entry:FindFirstChild(CODE_NAME .. #pieces + 1) :: StringValue?
		if not value then break end
		table.insert(pieces, value.Value)
	end
	return table.concat(pieces)
end

--- The compiler that made it, or nil if this version of the plugin doesn't have that one
function CompileHistory.GetCompiler(entry: Entry): any?
	for _, compiler in Compilers:GetCompilers() do
		if compiler.Version == entry:GetAttribute(COMPILER) then
			return compiler
		end
	end
	return nil
end

--- Builds it again from its code, without putting it in the place. This can take a moment for a large one.
function CompileHistory.CreateModel(entry: Entry): Model?
	local compiler = CompileHistory.GetCompiler(entry) or Compilers:GetSelectedCompiler()
	local success, result = pcall(function()
		return (compiler:Decompile(CompileHistory.GetCode(entry), { Offset = Vector3.zero, ShowTODO = false }))
	end)
	if not success then
		Logger.warn(`Failed to show "{entry.Name}": {result}`)
		return nil
	end
	local model = Instance.new("Model")
	for _, instance in result do
		instance.Parent = model
	end
	return model
end

function CompileHistory.Rename(entries: {Entry}, name: string)
	name = name:match("^%s*(.-)%s*$") :: string
	if name == "" then return end
	ExtractedUtil.HistoricEvent("RenameCompile", "Rename Compile", function()
		for _, entry in entries do
			entry.Name = name
		end
	end)
end

function CompileHistory.Delete(entries: {Entry})
	ExtractedUtil.HistoricEvent("DeleteCompile", "Delete Compile", function()
		for _, entry in entries do
			entry.Parent = nil -- What is destroyed can't be brought back with an undo
		end
	end)
	Refresh()
end

Refresh()

return CompileHistory
