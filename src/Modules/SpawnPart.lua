local Selection = game:GetService("Selection")

local ExtractedUtil = require(script.Parent.ExtractedUtil)
local PartDefaults = require(script.Parent.PartDefaults)
local PluginSettings = require(script.Parent.PluginSettings)

--- Places a copy of a part in front of the camera
return function(part: BasePart): BasePart?
	local new_part

	ExtractedUtil.HistoricEvent("InsertPart", "Insert Part", function()
		new_part = part:Clone()
		PartDefaults.Apply(new_part)
		local distance = (new_part.Size.X + new_part.Size.Y + new_part.Size.Z) / 3 * 1.5 + 10
		new_part.Position = ExtractedUtil.GetInsertPoint(distance, new_part.Size.Y / 2)
		ExtractedUtil.RoundPos(new_part)

		new_part.Parent = workspace

		if PluginSettings.Get("SelectSpawnedPart") then
			Selection:Set({new_part})
		end

		if ExtractedUtil.IsSpecialTemplate(new_part) then
			local materials = ExtractedUtil.FindMaterials(PluginSettings.Get("TemplateMaterial"))
			if not materials[1] or #materials > 32 then return end
			ExtractedUtil.ApplyTemplates({new_part}, materials[1])
			new_part.Color = materials[1].Color
		end
	end)

	return new_part
end
