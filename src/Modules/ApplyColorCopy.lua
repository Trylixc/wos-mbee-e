local Logger = require(script.Parent.Logger)

-- The parts that shine in their own color
local LIGHTS = {
	Light = true,
	Spotlight = true,
}

local ApplyColorCopy = {}

function ApplyColorCopy.IsLight(part: BasePart): boolean
	return LIGHTS[part.Name] == true
end

--- Gives what's in a part and takes on its color that color
function ApplyColorCopy.Apply(Object: BasePart?)
	if not Object then
		Logger.warn("COLOR COPY FAIL, NO OBJECT")
		return
	end

	local is_light = ApplyColorCopy.IsLight(Object)
	for _, v in pairs(Object:GetChildren()) do
		if is_light and v:IsA("Light") then v.Color = Object.Color end
		if v.Name ~= "ColorCopy" and not Object:HasTag("ColorTexture") then continue end
		if v:IsA("SpecialMesh") then v.VertexColor = Vector3.new(Object.Color.R, Object.Color.G, Object.Color.B) end
		if v:IsA("Texture") or v:IsA("Decal") then (v :: any).Color3 = Object.Color end
	end
end

return ApplyColorCopy
