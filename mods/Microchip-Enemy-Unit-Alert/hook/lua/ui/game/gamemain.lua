local Config = import('/mods/Microchip-Enemy-Unit-Alert/modules/settings.lua')
local Groups = import('/mods/Microchip-Enemy-Unit-Alert/modules/groups.lua')
local worker
local alertQueue = {}

local function VisibleUnits()
    if MicrochipGetVisibleEnemies then return MicrochipGetVisibleEnemies() or {} end
    local info = GetRolloverInfo()
    local units = {}
    if info and info.health and info.userUnit then
        table.insert(units, info.userUnit)
        if info.focus and info.focus.health and info.focus.userUnit then
            table.insert(units, info.focus.userUnit)
        end
    end
    return units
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
    alertQueue = {}
    local nextSendTick = 0
    local warnedAboutDrawing = false
    local ping = import('/lua/ui/game/ping.lua')
    local chat = import('/lua/ui/game/chat/ChatController.lua')
    while GetFocusArmy() == focus and not IsObserver() do
        local settings = Config.Settings()
        local hasRules = settings.defaultBombers ~= false or next(settings.units) ~= nil
        if hasRules and settings.enabled and ping.OriginalFocusArmy == focus and (settings.marker or settings.ping or settings.chat) then
            local now = GetSystemTimeSeconds()
            local visible, candidates = {}, {}
            for _, unit in ipairs(VisibleUnits()) do
                if not unit:IsDead() and not IsAlly(focus, unit:GetArmy()) and unit.GetFractionComplete
                    and Config.Selected(settings, unit:GetUnitId(), unit:GetBlueprint()) then
                    table.insert(candidates, {unit = unit, id = unit:GetEntityId(), blueprint = unit:GetUnitId(),
                        structure = unit:IsInCategory('STRUCTURE'), bomber = unit:IsInCategory('BOMBER'),
                        position = unit:GetPosition(), building = unit:GetFractionComplete() < 1})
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
                for _, member in ipairs(group.members) do
                    local old = leaderOf[member.id]
                    if old and old ~= id then retired[old] = true end
                    leaderOf[member.id] = id
                end
                local unit, position = group.seed.unit, group.position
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
                    reported[id] = {stage = stage, time = now, position = position}
                    local name = Config.UnitName(unit:GetBlueprint(), unit:GetUnitId())
                    local army = GetArmiesTable().armiesTable[focus]
                    local role = LOC(unit:GetBlueprint().Description or '')
                    if role ~= '' and role ~= name then name = role .. ' (' .. name .. ')' end
                    if settings.ping and (not lastAttackTime or now - lastAttackTime >= settings.overallPingDelay)
                        and NeedsAttackPing(group, lastPing, now, settings.repeatDelay) then
                        table.insert(alertQueue, {id = id, kind = 'ping', strategic = unit:IsInCategory('STRATEGICBOMBER')})
                    end
                    if settings.marker and not ping.MicrochipUpdateSighting(id, position, focus - 1) then
                        table.insert(alertQueue, {id = id, kind = 'marker', name = name, color = army.color})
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
            -- FAF shares one sim-side allowance across marker and attack pings.
            local tick = GameTick()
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
                        for index = table.getn(alertQueue), 1, -1 do
                            if alertQueue[index].kind == 'ping' then table.remove(alertQueue, index) end
                        end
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
        else
            alertQueue = {}
        end
        WaitSeconds(0.5)
    end
end

function MicrochipClearMarkers()
    for i = table.getn(alertQueue), 1, -1 do
        if alertQueue[i].kind == 'marker' then table.remove(alertQueue, i) end
    end
    local focus = GetFocusArmy()
    local ping = import('/lua/ui/game/ping.lua')
    if focus > 0 and not SessionIsReplay() and not IsObserver() and focus == ping.OriginalFocusArmy then
        ping.MicrochipClearAlertMarkers(focus - 1)
    end
end

function MicrochipClearActiveAlerts()
    alertQueue = {}
    MicrochipClearMarkers()
end

local PreviousCreateUI = CreateUI
function CreateUI(isReplay)
    local result = PreviousCreateUI(isReplay)
    if worker then KillThread(worker); worker = nil end
    local focus = GetFocusArmy()
    if not isReplay and not SessionIsReplay() and focus > 0 and not IsObserver() then
        worker = ForkThread(Monitor, focus)
    end
    return result
end
