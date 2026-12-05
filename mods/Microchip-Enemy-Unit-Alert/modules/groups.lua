-- A group covers selected units of one blueprint within 30 map units of its seed.
local rangeSquared = 30 * 30

function Build(units)
    table.sort(units, function(a, b) return a.id < b.id end)
    local groups, byType = {}, {}
    for _, item in ipairs(units) do
        -- Structures get an individual sighting at their own coordinates.
        local candidates = {}
        if not item.structure then
            candidates = byType[item.blueprint] or {}
            byType[item.blueprint] = candidates
        end
        local group
        for _, candidate in ipairs(candidates) do
            local dx = item.position[1] - candidate.seed.position[1]
            local dz = item.position[3] - candidate.seed.position[3]
            if dx * dx + dz * dz <= rangeSquared then group = candidate; break end
        end
        if not group then
            group = {seed = item, members = {}, position = {0, 0, 0}, building = 0}
            table.insert(groups, group)
            table.insert(candidates, group)
        end
        table.insert(group.members, item)
        if item.building then group.building = group.building + 1 end
        for axis = 1, 3 do group.position[axis] = group.position[axis] + item.position[axis] end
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
