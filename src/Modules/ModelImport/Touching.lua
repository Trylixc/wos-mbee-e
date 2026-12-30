--!native
--!optimize 2
-- Finds out which parts touch each other, going by their real shape: a wedge is only half of a block
export type PartSpec = { IsWedge: boolean, CFrame: CFrame, Size: Vector3 }

export type Shape = {
    IsWedge: boolean,
    Center: Vector3,
    Right: Vector3, Up: Vector3, Back: Vector3,
    HalfX: number, HalfY: number, HalfZ: number,
    Normals: {Vector3}, -- Of its faces. Opposite ones only count once.
    Edges: {Vector3}, -- Their directions
    Low: Vector3, -- The corners of the upright box around it
    High: Vector3,
}

local Touching = {}

Touching.MAX_GAP = 0.01 -- Studs, between two parts that count as touching

function Touching.GetShape(spec: PartSpec): Shape
    local cframe, half = spec.CFrame, spec.Size / 2
    local right, up, back = cframe.RightVector, cframe.UpVector, -cframe.LookVector
    local reach = Vector3.new(
        math.abs(right.X) * half.X + math.abs(up.X) * half.Y + math.abs(back.X) * half.Z,
        math.abs(right.Y) * half.X + math.abs(up.Y) * half.Y + math.abs(back.Y) * half.Z,
        math.abs(right.Z) * half.X + math.abs(up.Z) * half.Y + math.abs(back.Z) * half.Z
    )
    local normals, edges = { right, up, back }, { right, up, back }
    if spec.IsWedge then
        table.insert(normals, (up * half.Z - back * half.Y).Unit)
        table.insert(edges, (up * half.Y + back * half.Z).Unit)
    end
    return {
        IsWedge = spec.IsWedge,
        Center = cframe.Position,
        Right = right, Up = up, Back = back,
        HalfX = half.X, HalfY = half.Y, HalfZ = half.Z,
        Normals = normals,
        Edges = edges,
        Low = cframe.Position - reach,
        High = cframe.Position + reach,
    }
end

function Touching.Move(shape: Shape, by: Vector3)
    shape.Center += by
    shape.Low += by
    shape.High += by
end

--- How far it goes from its center in a direction, and in the opposite one (which is negative)
local function GetReach(shape: Shape, direction: Vector3): (number, number)
    local x = math.abs(shape.Right:Dot(direction)) * shape.HalfX
    local y, z = shape.Up:Dot(direction) * shape.HalfY, shape.Back:Dot(direction) * shape.HalfZ
    if shape.IsWedge then -- It has no corner at the top in front
        return x + math.max(z - y, y + z, -y - z), -x + math.min(z - y, y + z, -y - z)
    end
    local reach = x + math.abs(y) + math.abs(z)
    return reach, -reach
end

--- Two shapes are apart if there is a direction to look from in which there is a gap between them. Returns the
--- widest one and which way it is from `a` to `b`, or nil if they touch. If they're far apart, then the real
--- distance can be a bit more.
function Touching.GetGap(a: Shape, b: Shape): (number?, Vector3?)
    local offset = b.Center - a.Center
    local widest, widest_direction = Touching.MAX_GAP, nil
    local function Try(direction: Vector3)
        local distance = offset:Dot(direction)
        local a_high, a_low = GetReach(a, direction)
        local b_high, b_low = GetReach(b, direction)
        local ahead, behind = distance + b_low - a_high, a_low - distance - b_high
        if ahead > widest then widest, widest_direction = ahead, direction end
        if behind > widest then widest, widest_direction = behind, -direction end
    end
    for _, normal in a.Normals do Try(normal) end
    for _, normal in b.Normals do Try(normal) end
    for _, edge in a.Edges do
        for _, other_edge in b.Edges do
            local direction = edge:Cross(other_edge)
            local length = direction.Magnitude
            if length > 1e-3 then Try(direction / length) end
        end
    end
    if not widest_direction then return nil, nil end
    return widest, widest_direction
end

--- How far the upright boxes around two shapes are apart. The shapes themselves are at least as far.
function Touching.GetBoxGap(a: Shape, b: Shape): number
    return Vector3.zero:Max(a.Low - b.High):Max(b.Low - a.High).Magnitude
end

--- Returns pairs of indexes in the list
function Touching.FindPairs(shapes: {Shape}, pause: ()->()): {{number}}
    local order = table.create(#shapes)
    for i = 1, #shapes do order[i] = i end
    table.sort(order, function(a, b)
        local low_a, low_b = shapes[a].Low.Y, shapes[b].Low.Y
        return if low_a == low_b then a < b else low_a < low_b
    end)

    local max_gap = Touching.MAX_GAP
    local pairs_found: {{number}} = {}
    local open: {number} = {} -- Those that reach the height it's at
    for _, index in order do
        pause()
        local shape = shapes[index]
        local still_open = {}
        for _, other_index in open do
            local other = shapes[other_index]
            if other.High.Y + max_gap < shape.Low.Y then continue end
            table.insert(still_open, other_index)
            if other.Low.X <= shape.High.X + max_gap and shape.Low.X <= other.High.X + max_gap
                and other.Low.Z <= shape.High.Z + max_gap and shape.Low.Z <= other.High.Z + max_gap
                and not Touching.GetGap(shape, other)
            then
                table.insert(pairs_found, { index, other_index })
            end
        end
        table.insert(still_open, index)
        open = still_open
    end
    return pairs_found
end

--- Keeps track of what is held together. `GetGroup` returns the same number for everything in one group.
function Touching.NewGroups(count: number)
    local group_of = table.create(count)
    for i = 1, count do group_of[i] = i end

    local function GetGroup(index: number): number
        while group_of[index] ~= index do
            group_of[index] = group_of[group_of[index]]
            index = group_of[index]
        end
        return index
    end
    local function Join(a: number, b: number)
        group_of[GetGroup(a)] = GetGroup(b)
    end
    --- Everything in the largest group, and a list for each of the others
    local function GetMembers(): ({number}, {{number}})
        local members: {[number]: {number}} = {}
        local lists: {{number}} = {}
        for i = 1, count do
            local group = GetGroup(i)
            if not members[group] then
                members[group] = {}
                table.insert(lists, members[group])
            end
            table.insert(members[group], i)
        end
        local largest = 1
        for i, list in lists do
            if #list > #lists[largest] then largest = i end
        end
        return table.remove(lists, largest) or {}, lists
    end
    return { GetGroup = GetGroup, Join = Join, GetMembers = GetMembers }
end

return Touching
