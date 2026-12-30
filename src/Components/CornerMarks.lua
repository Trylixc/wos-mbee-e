-- A mark in each corner of the thing that they're in
local Fusion = require(script.Parent.Parent.Packages.fusion)
type UsedAs<T> = Fusion.UsedAs<T>

local THICKNESS = 2

local function CornerMarks(
    scope: Fusion.Scope<typeof(Fusion)>,
    props: {
        Color: UsedAs<Color3>,
        Length: number,
        Outside: UsedAs<number>, -- How many pixels they are outside of it. Below 0 they're inside.
        Transparency: number?,
    }
): Fusion.Child
    local marks = {}
    for x = 0, 1 do
        for y = 0, 1 do
            for _, size in {
                UDim2.fromOffset(props.Length, THICKNESS),
                UDim2.fromOffset(THICKNESS, props.Length),
            } do
                table.insert(marks, scope:New "Frame" {
                    Name = "Mark",
                    BackgroundColor3 = props.Color,
                    BackgroundTransparency = props.Transparency or 0,
                    AnchorPoint = Vector2.new(x, y),
                    Position = scope:Computed(function(use)
                        local outside = use(props.Outside)
                        return UDim2.new(x, (x * 2 - 1) * outside, y, (y * 2 - 1) * outside)
                    end),
                    Size = size,
                })
            end
        end
    end
    return marks
end

return CornerMarks
