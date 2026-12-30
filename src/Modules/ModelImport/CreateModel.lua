-- Makes the parts of an imported model
local AllParts = require(script.Parent.Parent.AllParts)
local ExtractedUtil = require(script.Parent.Parent.ExtractedUtil)
local GetPartSpecs = require(script.Parent.GetPartSpecs)

type PartSpec = GetPartSpecs.PartSpec

local FACES = { "Top", "Bottom", "Left", "Right", "Front", "Back" }

--- `welds` are pairs of indexes in the list of parts
return function(name: string, specs: {PartSpec}, material: BasePart, welds: {{number}}?): Model
    local function CreateTemplate(shape: string): BasePart
        local template = AllParts:GetPartsHash()[shape].Instance:Clone()
        ExtractedUtil.ApplyTemplates({ template }, material.Name)
        template.Color = material.Color
        template.Anchored = true
        for _, face in FACES do -- The game doesn't weld onto smooth ones, and the "Block" template has those
            (template :: any)[face .. "Surface"] = Enum.SurfaceType.Universal
        end
        return template
    end
    local block, wedge = CreateTemplate("Block"), CreateTemplate("Wedge")

    local model = Instance.new("Model")
    model.Name = name
    local parts = table.create(#specs)
    for i, spec in specs do
        local part = (if spec.IsWedge then wedge else block):Clone()
        part.Size = spec.Size
        part.CFrame = spec.CFrame
        part.Parent = model
        parts[i] = part
    end
    for _, pair in welds or {} do
        local part, other = parts[pair[1]], parts[pair[2]]
        local weld = Instance.new("Weld")
        weld.C0 = part.CFrame:ToObjectSpace(other.CFrame) -- Before the parts, or they'd be moved together
        weld.Part0 = part
        weld.Part1 = other
        weld.Parent = part
    end
    block:Destroy()
    wedge:Destroy()
    return model
end
