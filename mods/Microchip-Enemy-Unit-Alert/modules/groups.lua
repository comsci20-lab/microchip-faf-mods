-- Ordinary mobile units group around a seed; bombers link to nearby wingmates.
local unitRange, bomberRange = 30, 90

local function Nearby(a, b, limit)
    local dx = a.position[1] - b.position[1]
    local dz = a.position[3] - b.position[3]
    return dx * dx + dz * dz <= limit
end

-- Store indices into the ID-sorted array so each breadth-first step can recover
-- the original peer order regardless of which grid cells the search visits first.
local function Index(units)
    local grids = {}
    for index, item in ipairs(units) do
        if not item.structure then
            local grid = grids[item.blueprint]
            if not grid then
                grid = {width = item.bomber and bomberRange or unitRange, remaining = 0}
                grids[item.blueprint] = grid
            end
            local x = math.floor(item.position[1] / grid.width)
            local z = math.floor(item.position[3] / grid.width)
            local column = grid[x]
            if not column then column = {}; grid[x] = column end
            local cell = column[z]
            if not cell then cell = {count = 0}; column[z] = cell end
            cell.count = cell.count + 1
            cell[cell.count] = index
            grid.remaining = grid.remaining + 1
        end
    end
    return grids
end

local function AddNeighbours(units, grid, assigned, group, member, radius)
    local x = math.floor(member.position[1] / grid.width)
    local z = math.floor(member.position[3] / grid.width)
    local span = math.ceil(radius / grid.width)
    local limit = radius * radius
    local found
    for cx = x - span, x + span do
        local column = grid[cx]
        if column then
            for cz = z - span, z + span do
                local cell = column[cz]
                if cell then
                    -- Compact in place. Later wingmates only visit unclaimed candidates.
                    local kept = 0
                    for i = 1, cell.count do
                        local index = cell[i]
                        local other = units[index]
                        if not assigned[other.id] then
                            if Nearby(member, other, limit) then
                                assigned[other.id] = true
                                grid.remaining = grid.remaining - 1
                                if not found then found = {} end
                                table.insert(found, index)
                            else
                                kept = kept + 1
                                cell[kept] = index
                            end
                        end
                    end
                    if kept == 0 then column[cz] = nil else cell.count = kept end
                end
            end
        end
    end
    if found then
        table.sort(found)
        for _, index in ipairs(found) do table.insert(group.members, units[index]) end
    end
end

function Build(units)
    table.sort(units, function(a, b) return a.id < b.id end)
    local groups, grids, assigned = {}, Index(units), {}
    for _, seed in ipairs(units) do
        if not assigned[seed.id] then
            local group = {seed = seed, members = {seed}, position = {0, 0, 0}, building = 0}
            table.insert(groups, group)
            assigned[seed.id] = true
            local grid = grids[seed.blueprint]
            if not seed.structure then grid.remaining = grid.remaining - 1 end
            local index = 1
            while index <= table.getn(group.members) do
                local member = group.members[index]
                if member.building then group.building = group.building + 1 end
                for axis = 1, 3 do group.position[axis] = group.position[axis] + member.position[axis] end
                if not seed.structure and grid.remaining > 0 and (index == 1 or seed.bomber) then
                    AddNeighbours(units, grid, assigned, group, member, seed.bomber and bomberRange or unitRange)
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
