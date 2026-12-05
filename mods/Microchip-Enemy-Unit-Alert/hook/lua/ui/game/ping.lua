-- FAF assigns marker IDs in the sim and may reuse a deleted ID.
local markersByOwner = {}
local pending = {}
local retired = {}
local nextOrder = 0
local alertGeneration = 0

local function MoveMarker(marker, owner, id, position)
    local dx = position[1] - marker.location[1]
    local dz = position[3] - marker.location[3]
    if dx * dx + dz * dz > 1 then
        marker.location = position
        UpdateMarker({Owner = owner, ID = id, Action = 'move', Location = position})
    end
end

local originalDisplayPing = DisplayPing
function DisplayPing(batch)
    for _, data in ipairs(batch) do
        local slots = markersByOwner[data.Owner]
        if data.Action == 'flush' then
            markersByOwner = {}
            pending = {}
            retired = {}
        elseif data.Action == 'delete' and slots then
            slots[data.ID] = nil
        elseif data.Action == 'move' and slots and slots[data.ID] then
            slots[data.ID].location = data.Location
        elseif data.Marker and data.ID and not data.Action then
            slots = slots or {}
            markersByOwner[data.Owner] = slots
            local marker = slots[data.ID]
            if not data.Renew or not marker then
                nextOrder = nextOrder + 1
                slots[data.ID] = {
                    order = nextOrder, unit = data.MicrochipAlertUnit,
                    location = data.Location,
                }
            end
            if data.MicrochipAlertUnit and data.Owner == GetFocusArmy() - 1 then
                local unit = data.MicrochipAlertUnit
                local stale = (data.MicrochipAlertGeneration or 0) < alertGeneration
                local latest = pending[unit]
                if not stale then pending[unit] = nil end
                -- A delayed original and its retry can both be accepted.
                local duplicate = false
                if not stale and not data.Renew then
                    for otherID, other in pairs(slots) do
                        if otherID ~= data.ID and other.unit == unit and not other.removing then
                            duplicate = true
                            break
                        end
                    end
                end
                if stale or retired[unit] or duplicate then
                    if not slots[data.ID].removing then
                        slots[data.ID].removing = true
                        UpdateMarker({Owner = data.Owner, ID = data.ID, Action = 'delete'})
                    end
                    if not stale then retired[unit] = nil end
                elseif latest then MoveMarker(slots[data.ID], data.Owner, data.ID, latest.position) end
            end
        end
    end
    return originalDisplayPing(batch)
end

function MicrochipClearAlertMarkers(owner)
    alertGeneration = alertGeneration + 1
    pending, retired = {}, {}
    for id, marker in pairs(markersByOwner[owner] or {}) do
        if marker.unit and not marker.removing then
            marker.removing = true
            UpdateMarker({Owner = owner, ID = id, Action = 'delete'})
        end
    end
end

function MicrochipRetireSighting(unit, owner)
    if pending[unit] then retired[unit] = true end
    for id, marker in pairs(markersByOwner[owner] or {}) do
        if marker.unit == unit and not marker.removing then
            marker.removing = true
            UpdateMarker({Owner = owner, ID = id, Action = 'delete'})
        end
    end
end

function MicrochipUpdateSighting(unit, position, owner)
    retired[unit] = nil
    if pending[unit] then
        pending[unit].position = position
        return true
    end
    local found = false
    for markerOwner, slots in pairs(markersByOwner) do
        for id, marker in pairs(slots) do
            if marker.unit == unit and not marker.removing then
                found = true
                if markerOwner == owner then
                    MoveMarker(marker, owner, id, position)
                    return true
                end
            end
        end
    end
    return found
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
    pending[unit] = {position = data.Location, data = data, tick = GameTick()}
    data.MicrochipAlertUnit = unit
    data.MicrochipAlertGeneration = alertGeneration
    SimCallback({Func = 'SpawnPing', Args = data}, false)
    return true
end

-- A rate-limited SpawnPing receives no acknowledgement from the simulation.
function MicrochipRetryMarker(owner, tick)
    local oldest, request
    for unit, item in pairs(pending) do
        if not retired[unit] and item.data.Owner == owner and tick - item.tick >= 50
            and (not request or item.tick < request.tick) then
            oldest, request = unit, item
        end
    end
    if request then
        local data = table.merged(request.data, {Location = request.position})
        return MicrochipRequestMarker(oldest, data)
    end
    return false
end
