local Config = import('/mods/Microchip-Enemy-Unit-Alert/modules/settings.lua')
local Groups = import('/mods/Microchip-Enemy-Unit-Alert/modules/groups.lua')
local worker
local alertQueue = {}
local queued = {ping = {}, marker = {}}

local function Enqueue(kind, id, strategic, name, color)
    local item = queued[kind][id]
    if not item then
        item = {kind = kind, id = id}
        queued[kind][id] = item
        table.insert(alertQueue, item)
    end
    item.strategic, item.name, item.color = strategic, name, color
end

local function ClearQueue(kind, keep)
    local left = 0
    local count = table.getn(alertQueue)
    for i = 1, count do
        local item = alertQueue[i]
        if (not kind or item.kind == kind) and (not keep or not keep(item.id, item.kind)) then
            queued[item.kind][item.id] = nil
        else
            left = left + 1
            alertQueue[left] = item
        end
    end
    -- FAF's Lua keeps a separate array length for table.insert and table.remove.
    for i = count, left + 1, -1 do table.remove(alertQueue) end
end

local latestSightings = {}

function MicrochipReceiveSightings(snapshot)
    if snapshot.army == GetFocusArmy() then latestSightings = snapshot.units end
end

-- Group membership can change in fog without any individual unit moving.
local function NeedsAttackPing(group, history, now, delay)
    local changed = false
    for _, member in ipairs(group.members) do
        local last = history[member.id]
        if not last then
            changed = true
        elseif member.structure then
            return false
        else
            if now - last.time < delay then return false end
            local dx, dz = member.position[1] - last.x, member.position[3] - last.z
            if dx * dx + dz * dz > 1 then changed = true end
        end
    end
    return changed
end

local function Monitor(focus)
    local reported, leaderOf = {}, {}
    local lastPing = {}
    local circledMembers = {}
    local lastAttackTime
    local lastSeen, nextCleanup = {}, 0
    local processed, rules, selected
    local visible = {}
    ClearQueue()
    local nextSendTick = 0
    local warnedAboutDrawing = false
    local ping = import('/lua/ui/game/ping.lua')
    local chat = import('/lua/ui/game/chat/ChatController.lua')
    while GetFocusArmy() == focus and not IsObserver() do
        local settings = Config.Settings()
        local hasRules = settings.defaultBombers ~= false or next(settings.units) ~= nil
        if hasRules and settings.enabled and ping.OriginalFocusArmy == focus and (settings.marker or settings.ping or settings.chat) then
            local now = GetSystemTimeSeconds()
            local tick = GameTick()
            -- Options.Save replaces the settings table. Re-evaluate the current sample on a rule change.
            if rules ~= settings then
                processed, rules, selected = nil, settings, {}
                local function Keep(id, kind)
                    local key = reported[id] and reported[id].blueprint
                    local bp = key and __blueprints[key]
                    return settings[kind] and bp and Config.Selected(settings, key, bp)
                end
                ClearQueue(nil, Keep)
                ping.MicrochipPrunePending(tick, Keep)
            end
            if processed ~= latestSightings then
                processed = latestSightings
                visible = {}
                local candidates = {}
                for _, sighting in ipairs(latestSightings) do
                    local key = sighting.blueprint
                    if selected[key] == nil then
                        local bp = __blueprints[key]
                        selected[key] = bp and Config.Selected(settings, key, bp) or false
                    end
                    if selected[key] then
                        table.insert(candidates, sighting)
                    end
                end
                local groups = Groups.Build(candidates)
                local retired, present, claimed = {}, {}, {}
                for _, member in ipairs(candidates) do present[member.id] = true end
                for _, group in ipairs(groups) do
                    local id = group.seed.id
                    -- Keep the same marker when its original representative leaves vision.
                    local prior = leaderOf[id]
                    if prior and reported[prior] and not present[prior] and not claimed[prior] then id = prior end
                    claimed[id] = true
                    if not group.seed.structure then lastSeen[id] = tick end
                    for _, member in ipairs(group.members) do
                        local old = leaderOf[member.id]
                        if old and old ~= id then retired[old] = true end
                        leaderOf[member.id] = id
                        if not member.structure then lastSeen[member.id] = tick end
                    end
                    local position = group.position
                    visible[id] = group
                    local count = table.getn(group.members)
                    local stage = count .. '/' .. group.building
                    local previous = reported[id]
                    local stageChanged = not previous or previous.stage ~= stage
                    local moved = false
                    if previous and now - math.max(previous.time, lastPing[id] and lastPing[id].time or 0) >= settings.repeatDelay then
                        local dx, dz = position[1] - previous.position[1], position[3] - previous.position[3]
                        moved = dx * dx + dz * dz > 1
                    end
                    if count > 1 and (settings.marker or settings.ping) then
                        local firstSighting = true
                        for _, member in ipairs(group.members) do
                            if circledMembers[member.id] then firstSighting = false end
                            circledMembers[member.id] = true
                        end
                        if firstSighting then
                            local color = GetArmiesTable().armiesTable[focus].color
                            local ok, reason = pcall(Groups.Draw, group, color)
                            if not ok and not warnedAboutDrawing then
                                WARN('Microchip Enemy Unit Alert: circle drawing failed: ' .. tostring(reason))
                                warnedAboutDrawing = true
                            end
                        end
                    end
                    if stageChanged or moved then
                        reported[id] = {stage = stage, time = now, position = position, blueprint = group.seed.blueprint}
                        local bp = __blueprints[group.seed.blueprint]
                        local name = Config.UnitName(bp, group.seed.blueprint)
                        local army = GetArmiesTable().armiesTable[focus]
                        local role = LOC(bp.Description or '')
                        if role ~= '' and role ~= name then name = role .. ' (' .. name .. ')' end
                        if settings.ping and (not lastAttackTime or now - lastAttackTime >= settings.overallPingDelay)
                            and NeedsAttackPing(group, lastPing, now, settings.repeatDelay) then
                            Enqueue('ping', id, group.seed.strategic)
                        end
                        if settings.marker and not ping.MicrochipUpdateSighting(id, position, focus - 1) then
                            Enqueue('marker', id, nil, name, army.color)
                        end
                        if settings.chat and stageChanged then
                            local suffix = group.building == count and ' under construction.' or ' spotted.'
                            SessionSendChatMessage(chat.FindClients(), {
                                from = army.nickname, to = 'allies', text = 'Enemy ' .. (role ~= '' and role or name) .. suffix,
                                Chat = true, Identifier = 'Chat',
                            })
                        end
                    end
                end
                for id in pairs(retired) do
                    if not visible[id] then
                        reported[id] = nil
                        ping.MicrochipRetireSighting(id, focus - 1)
                    end
                end
            end
            -- Only mobile contacts age out. Retain marker owners, pending work, and active cooldowns.
            ping.MicrochipPrunePending(tick)
            if tick >= nextCleanup then
                nextCleanup = tick + 300
                local pinned = ping.MicrochipTrackedSightings()
                for id, seen in pairs(lastSeen) do
                    local last = lastPing[id]
                    if tick - seen >= 3000 and not pinned[id] and not queued.marker[id] and not queued.ping[id]
                        and (not last or now - last.time >= settings.repeatDelay) then
                        lastSeen[id], reported[id], leaderOf[id], circledMembers[id], lastPing[id] = nil, nil, nil, nil, nil
                    end
                end
            end
            -- FAF shares one sim-side allowance across marker and attack pings.
            while alertQueue[1] and tick >= nextSendTick do
                local nextIndex = 1
                if alertQueue[1].kind == 'ping' and not alertQueue[1].strategic then
                    for index, candidate in ipairs(alertQueue) do
                        if candidate.strategic and visible[candidate.id] then
                            nextIndex = index
                            break
                        end
                    end
                end
                local item = table.remove(alertQueue, nextIndex)
                queued[item.kind][item.id] = nil
                local group = visible[item.id]
                local owner = focus - 1
                local sent = false
                if item.kind == 'ping' and settings.ping and group
                    and (not lastAttackTime or now - lastAttackTime >= settings.overallPingDelay)
                    and NeedsAttackPing(group, lastPing, now, settings.repeatDelay) then
                    local data = table.merged(ping.PingTypes.attack, {Owner = owner, Location = group.position})
                    SimCallback({Func = 'SpawnPing', Args = data}, false)
                    lastAttackTime = now
                    -- Coalesce the current burst. Markers retain their place in the queue.
                    if settings.overallPingDelay > 0 then
                        ClearQueue('ping')
                    end
                    for _, member in ipairs(group.members) do
                        lastPing[member.id] = {time = now, x = member.position[1], z = member.position[3]}
                    end
                    sent = true
                elseif reported[item.id] and item.kind == 'marker' and settings.marker then
                    local position = reported[item.id].position
                    if not ping.MicrochipUpdateSighting(item.id, position, owner) then
                        local data = table.merged(ping.PingTypes.marker, {
                            Owner = owner, Location = position, Name = item.name, Color = item.color,
                        })
                        sent = ping.MicrochipRequestMarker(item.id, data)
                        if not sent then
                            queued.marker[item.id] = item
                            table.insert(alertQueue, 1, item)
                            break
                        end
                    end
                end
                if sent then nextSendTick = tick + 12 end
            end
            if settings.marker and not alertQueue[1] and tick >= nextSendTick
                and ping.MicrochipRetryMarker(focus - 1, tick) then
                nextSendTick = tick + 12
            end
        elseif rules then
            ClearQueue()
            ping.MicrochipPrunePending(GameTick(), function() return false end)
            processed, rules, selected, visible = nil, nil, nil, {}
        end
        WaitSeconds(0.5)
    end
end

function MicrochipClearMarkers()
    ClearQueue('marker')
    local focus = GetFocusArmy()
    local ping = import('/lua/ui/game/ping.lua')
    if focus > 0 and not SessionIsReplay() and not IsObserver() and focus == ping.OriginalFocusArmy then
        ping.MicrochipClearAlertMarkers(focus - 1)
    end
end

function MicrochipClearActiveAlerts()
    ClearQueue()
    MicrochipClearMarkers()
end

local PreviousCreateUI = CreateUI
function CreateUI(isReplay)
    latestSightings = {}
    local result = PreviousCreateUI(isReplay)
    if rawget(_G, 'UMT') then
        import('/mods/Microchip-Enemy-Unit-Alert/Main.lua').Main()
    end
    if worker then KillThread(worker); worker = nil end
    local focus = GetFocusArmy()
    if not isReplay and not SessionIsReplay() and focus > 0 and not IsObserver() then
        worker = ForkThread(Monitor, focus)
    end
    return result
end
