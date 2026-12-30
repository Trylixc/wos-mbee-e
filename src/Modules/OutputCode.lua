-- Puts the code of a build where the user can copy it: in a script in the workspace, or in several if
-- it's longer than a script can be
local ScriptEditorService = game:GetService("ScriptEditorService")

local CreateOutputScript = require(script.Parent.CreateOutputScript)
local Logger = require(script.Parent.Logger)
local PluginSettings = require(script.Parent.PluginSettings)

local OutputCode = {}

OutputCode.SCRIPT_NAME = "MBEEEOutput"
-- The most characters that a script or a StringValue can hold is 200,000
OutputCode.MAX_LENGTH = 199_999

function OutputCode.Split(code: string): {string}
	local pieces = {}
	for i = 1, #code, OutputCode.MAX_LENGTH do
		table.insert(pieces, code:sub(i, i + OutputCode.MAX_LENGTH - 1))
	end
	return pieces
end

function OutputCode.ClearScriptsOfName(name: string)
	repeat
		local sc = workspace:FindFirstChild(name)
		if sc then sc:Destroy() end
	until not workspace:FindFirstChild(name)
end

function OutputCode.ClearOld()
	OutputCode.ClearScriptsOfName("MBEOutput")
	OutputCode.ClearScriptsOfName(OutputCode.SCRIPT_NAME)
end

-- A plugin can't copy anything for the user. The most it can do is to have it selected.
local function Open(output_script: Script, is_selected: boolean?)
	local success, err = ScriptEditorService:OpenScriptDocumentAsync(output_script)
	if not success then
		Logger.warn(`Failed to open script document: {err}`)
	elseif is_selected then
		pcall(function()
			local document = ScriptEditorService:FindScriptDocument(output_script) :: ScriptDocument
			local last_line = document:GetLineCount()
			-- The cursor goes to the start, or the editor would scroll to the end of a very long line
			document:ForceSetSelectionAsync(1, 1, last_line, #document:GetLine(last_line) + 1)
		end)
	end
end

--- With `is_for_copying` the scripts are always opened, with their text selected. Otherwise it depends on
--- the settings whether they are.
function OutputCode.Show(code: string, is_for_copying: boolean?)
	local is_opened = is_for_copying or PluginSettings.Get("OpenCompilerScripts")

	if #code <= OutputCode.MAX_LENGTH then
		local output_script = assert(CreateOutputScript(code, OutputCode.SCRIPT_NAME, false))
		if is_opened then Open(output_script, is_for_copying) end
		return
	end

	Logger.warn(`COMPILE EXCEEDS {OutputCode.MAX_LENGTH} CHARACTERS ({#code}). AUTOMATICALLY SPLIT INTO MULTIPLE SCRIPTS.`)
	local folder = Instance.new("Folder")
	folder.Name = `{OutputCode.SCRIPT_NAME}_{math.round(tick())}`
	folder.Parent = workspace
	for i, piece in OutputCode.Split(code) do
		local output_script = assert(CreateOutputScript(piece, `Output #{i}`, false))
		output_script.Parent = folder
		if is_opened then Open(output_script, is_for_copying) end
	end
end

return OutputCode
