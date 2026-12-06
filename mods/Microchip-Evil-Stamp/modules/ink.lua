-- FAF exposes a point limit per stroke, but no remaining-ink query.
-- Keep a conservative local allowance shared by stamps and freehand painting.
local recent = {}
local window = 5
local capacity = 128

local function Used(now)
    local used = 0
    for i = table.getn(recent), 1, -1 do
        local entry = recent[i]
        if now < entry.time or now - entry.time >= window then
            table.remove(recent, i)
        else
            used = used + entry.points
        end
    end
    return used
end

function Record(points)
    local now = CurrentTime()
    Used(now)
    table.insert(recent, {time = now, points = points})
end

function Fits(samples)
    local cost = 0
    for _, stroke in ipairs(samples) do cost = cost + table.getn(stroke.CoordinatesX) end
    return Used(CurrentTime()) + cost <= capacity
end
