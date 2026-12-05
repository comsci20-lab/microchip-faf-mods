-- FAF assigns marker IDs in the sim and may reuse a deleted ID.
local markersByOwner = {}
local pending = {}
local nextOrder = 0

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
            local marker = slots[data.ID]
            if not data.Renew or not marker then
                nextOrder = nextOrder + 1
                slots[data.ID] = {
                    order = nextOrder, unit = data.MicrochipAlertUnit,
                    origin = data.MicrochipAlertOrigin or data.Location,
                }
            end
            if data.MicrochipAlertUnit and data.Owner == GetFocusArmy() - 1 then
                pending[data.MicrochipAlertUnit] = nil
            end
        end
    end
    return originalDisplayPing(batch)
end

function MicrochipCheckMarker(unit, position, owner)
    local found = pending[unit]
    local removing = false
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
                if markerOwner == owner and marker.removing then removing = true end
            end
        end
    end
    return found, removing
end

function MicrochipRequestMarker(unit, data)
    local slots = markersByOwner[data.Owner] or {}
    if MaxMarkers and MaxMarkers > 0 and table.getsize(slots) >= MaxMarkers then
        local oldestID
        for id, marker in pairs(slots) do
            if marker.removing then return false end
            if not oldestID or marker.order < slots[oldestID].order then oldestID = id end
        end
        slots[oldestID].removing = true
        UpdateMarker({Owner = data.Owner, ID = oldestID, Action = 'delete'})
        return false
    end
    pending[unit] = true
    data.MicrochipAlertUnit = unit
    data.MicrochipAlertOrigin = {data.Location[1], data.Location[2], data.Location[3]}
    SimCallback({Func = 'SpawnPing', Args = data}, false)
    return true
end
