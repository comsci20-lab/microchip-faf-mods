-- FAF assigns marker IDs in the sim and may reuse a deleted ID.
local markersByOwner = {}
local pending = {}

local originalDisplayPing = DisplayPing
function DisplayPing(batch)
    for _, data in ipairs(batch) do
        local slots = markersByOwner[data.Owner]
        if data.Action == 'flush' then
            markersByOwner = {}
            pending = {}
        elseif data.Action == 'delete' and slots then
            slots[data.ID] = nil
        elseif data.Marker and data.ID and not data.Action then
            slots = slots or {}
            markersByOwner[data.Owner] = slots
            slots[data.ID] = nil
            if data.MicrochipAlertUnit then
                slots[data.ID] = {unit = data.MicrochipAlertUnit, origin = data.MicrochipAlertOrigin or data.Location}
                if data.Owner == GetFocusArmy() - 1 then pending[data.MicrochipAlertUnit] = nil end
            end
        end
    end
    return originalDisplayPing(batch)
end

function MicrochipCheckMarker(unit, position, owner)
    local found = pending[unit]
    for markerOwner, slots in pairs(markersByOwner) do
        for id, marker in pairs(slots) do
            if marker.unit == unit then
                found = true
                if markerOwner == owner and not marker.removing then
                    local dx = position[1] - marker.origin[1]
                    local dz = position[3] - marker.origin[3]
                    if dx * dx + dz * dz > 1 then
                        marker.removing = true
                        UpdateMarker({Owner = owner, ID = id, Action = 'delete'})
                    end
                end
            end
        end
    end
    return found
end

function MicrochipRequestMarker(unit, data)
    pending[unit] = true
    data.MicrochipAlertUnit = unit
    data.MicrochipAlertOrigin = {data.Location[1], data.Location[2], data.Location[3]}
    SimCallback({Func = 'SpawnPing', Args = data}, false)
end
