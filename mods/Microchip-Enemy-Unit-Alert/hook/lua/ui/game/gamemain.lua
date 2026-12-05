local Config = import('/mods/Microchip-Enemy-Unit-Alert/modules/settings.lua')
local alertCooldownSeconds = 5
local worker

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

local function Monitor(focus)
    local reported = {}
    local lastPing = {}
    local queue = {}
    local nextSendTick = 0
    local ping = import('/lua/ui/game/ping.lua')
    local chat = import('/lua/ui/game/chat/ChatController.lua')
    while GetFocusArmy() == focus and not IsObserver() do
        local settings = Config.Settings()
        if settings.enabled and ping.OriginalFocusArmy == focus and (settings.marker or settings.ping or settings.chat) then
            local now = GetSystemTimeSeconds()
            local visible = {}
            for _, unit in ipairs(VisibleUnits()) do
                if not unit:IsDead() and not IsAlly(focus, unit:GetArmy()) and unit.GetFractionComplete
                    and Config.Selected(settings, unit:GetUnitId(), unit:GetBlueprint()) then
                    local id = unit:GetEntityId()
                    local stage = unit:GetFractionComplete() < 1 and 'building' or 'complete'
                    local position = unit:GetPosition()
                    visible[id] = position
                    local marked, removing = ping.MicrochipCheckMarker(id, position, focus - 1)
                    local previous = reported[id]
                    local stageChanged = not previous or previous.stage ~= stage
                    local moved = false
                    if previous and now - math.max(previous.time, lastPing[id] or 0) >= alertCooldownSeconds then
                        local dx, dz = position[1] - previous.x, position[3] - previous.z
                        moved = dx * dx + dz * dz > 1
                    end
                    if stageChanged or moved then
                        reported[id] = {stage = stage, time = now, x = position[1], z = position[3]}
                        local name = Config.UnitName(unit:GetBlueprint(), unit:GetUnitId())
                        local army = GetArmiesTable().armiesTable[focus]
                        local role = LOC(unit:GetBlueprint().Description or '')
                        if role ~= '' and role ~= name then name = role .. ' (' .. name .. ')' end
                        if settings.ping then
                            table.insert(queue, {id = id, kind = 'ping', position = position})
                        end
                        if settings.marker and (not marked or removing) then
                            table.insert(queue, {id = id, kind = 'marker', name = name, color = army.color})
                        end
                        if settings.chat and stageChanged then
                            local suffix = stage == 'building' and ' under construction.' or ' spotted (complete).'
                            SessionSendChatMessage(chat.FindClients(), {
                                from = army.nickname, to = 'allies', text = 'Enemy ' .. name .. suffix,
                                Chat = true, Identifier = 'Chat',
                            })
                        end
                    end
                end
            end
            -- FAF shares one sim-side allowance across marker and attack pings.
            local tick = GameTick()
            while queue[1] and tick >= nextSendTick do
                local item = table.remove(queue, 1)
                local position = visible[item.id]
                local owner = focus - 1
                local sent = false
                if item.kind == 'ping' and settings.ping and (not lastPing[item.id] or now - lastPing[item.id] >= alertCooldownSeconds) then
                    local data = table.merged(ping.PingTypes.attack, {Owner = owner, Location = position or item.position})
                    SimCallback({Func = 'SpawnPing', Args = data}, false)
                    lastPing[item.id] = now
                    sent = true
                elseif item.kind == 'marker' and settings.marker and position then
                    local marked, removing = ping.MicrochipCheckMarker(item.id, position, owner)
                    if removing then
                        table.insert(queue, 1, item)
                        break
                    end
                    if not marked then
                        local data = table.merged(ping.PingTypes.marker, {
                            Owner = owner, Location = position, Name = item.name, Color = item.color,
                        })
                        sent = ping.MicrochipRequestMarker(item.id, data)
                        if not sent then
                            table.insert(queue, 1, item)
                            break
                        end
                    end
                end
                if sent then nextSendTick = tick + 12 end
            end
        else
            queue = {}
        end
        WaitSeconds(0.5)
    end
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
