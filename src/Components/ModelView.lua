-- Shows a model in 3D. Drag to turn it, and scroll to get closer.
local Fusion = require(script.Parent.Parent.Packages.fusion)

local Children, OnEvent, Out, peek = Fusion.Children, Fusion.OnEvent, Fusion.Out, Fusion.peek
type UsedAs<T> = Fusion.UsedAs<T>

local FIELD_OF_VIEW = 30 -- Degrees, from top to bottom
local START_YAW = math.rad(35)
local START_PITCH = math.rad(28)
local MAX_PITCH = math.rad(89)
local RADIANS_PER_PIXEL = math.rad(0.5)
local ZOOM_PER_STEP = 0.85
local MIN_ZOOM = 0.15
local MAX_ZOOM = 2

local function ModelView(
    scope: Fusion.Scope<typeof(Fusion)>,
    props: {
        Model: UsedAs<Model?>,
        SpaceBelow: number, -- How many pixels at the bottom are kept free
        KeepZoom: boolean?, -- When there's another model to show
    }
): Fusion.Child
    local yaw = scope:Value(START_YAW)
    local pitch = scope:Value(START_PITCH)
    local zoom = scope:Value(1)
    local view_size = scope:Value(Vector2.one)
    local dragged_from: Vector3? = nil

    -- How far the model reaches from its center: sideways when it's turned around, and upwards
    local bounds = scope:Computed(function(use)
        local model = use(props.Model)
        if not model then return nil end
        local cframe, size = model:GetBoundingBox()
        return {
            Center = cframe.Position,
            Side = Vector2.new(size.X, size.Z).Magnitude / 2,
            Up = size.Y / 2,
        }
    end)

    local camera = scope:New "Camera" {
        FieldOfView = FIELD_OF_VIEW,
        CFrame = scope:Computed(function(use)
            local box = use(bounds)
            if not box then return CFrame.identity end
            local pitch = use(pitch)
            local sin, cos = math.abs(math.sin(pitch)), math.cos(pitch)
            local height = math.max(use(view_size).Y, 1)
            local space_below = math.min(props.SpaceBelow / height, 0.5)
            local tan_y = math.tan(math.rad(FIELD_OF_VIEW / 2))
            local tan_x = tan_y * use(view_size).X / height
            -- Just far enough for all of it to be in view, whichever way it's turned
            local distance = math.max(
                (box.Up * cos + box.Side * sin) / (tan_y * (1 - space_below)),
                box.Side / math.max(tan_x, 0.01)
            ) + box.Side * cos + box.Up * sin
            distance *= use(zoom)
            return CFrame.new(box.Center)
                * CFrame.Angles(0, use(yaw), 0)
                * CFrame.Angles(-pitch, 0, 0)
                * CFrame.new(0, -distance * tan_y * space_below, distance)
        end),
    } :: Camera

    if not props.KeepZoom then
        scope:Observer(bounds):onChange(function()
            zoom:set(1)
        end)
    end

    return scope:New "ViewportFrame" {
        Name = "ModelView",
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Active = true, -- Or the window under it could be scrolled
        CurrentCamera = camera,
        Ambient = Color3.fromRGB(150, 155, 165),
        LightColor = Color3.fromRGB(210, 210, 210),
        LightDirection = Vector3.new(-0.5, -1, -0.7),
        [Out "AbsoluteSize"] = view_size,

        [OnEvent "InputBegan"] = function(input: InputObject)
            if input.UserInputType == Enum.UserInputType.MouseButton1 then
                dragged_from = input.Position
            end
        end,
        [OnEvent "InputChanged"] = function(input: InputObject)
            if input.UserInputType == Enum.UserInputType.MouseWheel then
                zoom:set(math.clamp(peek(zoom) * ZOOM_PER_STEP ^ input.Position.Z, MIN_ZOOM, MAX_ZOOM))
            elseif input.UserInputType == Enum.UserInputType.MouseMovement and dragged_from then
                local moved = input.Position - dragged_from
                dragged_from = input.Position
                yaw:set(peek(yaw) - moved.X * RADIANS_PER_PIXEL)
                pitch:set(math.clamp(peek(pitch) + moved.Y * RADIANS_PER_PIXEL, -MAX_PITCH, MAX_PITCH))
            end
        end,
        [OnEvent "InputEnded"] = function(input: InputObject)
            if input.UserInputType == Enum.UserInputType.MouseButton1 then
                dragged_from = nil
            end
        end,
        -- Letting go of the button outside of it isn't noticed
        [OnEvent "MouseLeave"] = function()
            dragged_from = nil
        end,

        [Children] = {
            camera :: Fusion.Child,
            props.Model,
        },
    }
end

return ModelView
