-- Ordinary mobile units group around a seed; bombers link to nearby wingmates.
local rangeSquared = 30 * 30
local bomberRangeSquared = 90 * 90

local function Nearby(a, b, limit)
    local dx = a.position[1] - b.position[1]
    local dz = a.position[3] - b.position[3]
    return dx * dx + dz * dz <= limit
end

function Build(units)
    table.sort(units, function(a, b) return a.id < b.id end)
    local groups, byType, assigned = {}, {}, {}
    for _, item in ipairs(units) do
        if not item.structure then
            local peers = byType[item.blueprint] or {}
            byType[item.blueprint] = peers
            table.insert(peers, item)
        end
    end
    for _, seed in ipairs(units) do
        if not assigned[seed.id] then
            local group = {seed = seed, members = {seed}, position = {0, 0, 0}, building = 0}
            table.insert(groups, group)
            assigned[seed.id] = true
            local peers = byType[seed.blueprint] or {}
            local index = 1
            while index <= table.getn(group.members) do
                local member = group.members[index]
                if member.building then group.building = group.building + 1 end
                for axis = 1, 3 do group.position[axis] = group.position[axis] + member.position[axis] end
                if not seed.structure and (index == 1 or seed.bomber) then
                    local limit = seed.bomber and bomberRangeSquared or rangeSquared
                    for _, other in ipairs(peers) do
                        if not assigned[other.id] and Nearby(member, other, limit) then
                            assigned[other.id] = true
                            table.insert(group.members, other)
                        end
                    end
                end
                index = index + 1
            end
        end
    end
    for _, group in ipairs(groups) do
        local count = table.getn(group.members)
        for axis = 1, 3 do group.position[axis] = group.position[axis] / count end
    end
    return groups
end

function Draw(group, color)
    local center = group.position
    local radiusSquared = 0
    for _, item in ipairs(group.members) do
        local dx, dz = item.position[1] - center[1], item.position[3] - center[3]
        radiusSquared = math.max(radiusSquared, dx * dx + dz * dz)
    end
    local radius = math.sqrt(radiusSquared) + 4
    for _, view in pairs(import('/lua/ui/game/worldview.lua').GetWorldViews()) do
        local canvas = view.PaintingCanvas
        if canvas and not IsDestroyed(canvas) and canvas.Adapter and canvas:IsEnabledByGameOptions() then
            local points = {CoordinatesX = {}, CoordinatesY = {}, CoordinatesZ = {}}
            local size = SessionGetScenarioInfo().size
            for i = 0, 24 do
                local angle = 2 * math.pi * i / 24
                local x = math.max(0, math.min(size[1], center[1] + radius * math.cos(angle)))
                local z = math.max(0, math.min(size[2], center[3] + radius * math.sin(angle)))
                table.insert(points.CoordinatesX, x)
                table.insert(points.CoordinatesY, center[2])
                table.insert(points.CoordinatesZ, z)
            end
            local stroke = import('/lua/ui/game/painting/BrushStroke.lua').CreateBrushStroke(points, color)
            canvas.Adapter:SharePaintingBrushStroke(stroke)
            stroke:Destroy()
            return
        end
    end
end
