local Config = import('/mods/Microchip-Enemy-Unit-Alert/modules/settings.lua')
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
    local ping = import('/lua/ui/game/ping.lua')
    local chat = import('/lua/ui/game/chat/ChatController.lua')
    while GetFocusArmy() == focus and not IsObserver() do
        local settings = Config.Settings()
        if settings.enabled and ping.OriginalFocusArmy == focus and (settings.marker or settings.ping or settings.chat) then
            local now = GetSystemTimeSeconds()
            for _, unit in ipairs(VisibleUnits()) do
                if not unit:IsDead() and not IsAlly(focus, unit:GetArmy()) and unit.GetFractionComplete
                    and Config.Selected(settings, unit:GetUnitId(), unit:GetBlueprint()) then
                    local id = unit:GetEntityId()
                    local stage = unit:GetFractionComplete() < 1 and 'building' or 'complete'
                    local position = unit:GetPosition()
                    local marked = ping.MicrochipCheckMarker(id, position, focus - 1)
                    if reported[id] ~= stage then
                        reported[id] = stage
                        local name = Config.UnitName(unit:GetBlueprint(), unit:GetUnitId())
                        local army = GetArmiesTable().armiesTable[focus]
                        if settings.marker and not marked then
                            local data = table.merged(ping.PingTypes.marker, {
                                Owner = focus - 1, Location = position, Name = name, Color = army.color,
                            })
                            ping.MicrochipRequestMarker(id, data)
                        end
                        if settings.ping and (not lastPing[id] or now - lastPing[id] >= 60) then
                            lastPing[id] = now
                            local data = table.merged(ping.PingTypes.attack, {Owner = focus - 1, Location = position})
                            SimCallback({Func = 'SpawnPing', Args = data}, false)
                        end
                        if settings.chat then
                            local suffix = stage == 'building' and ' under construction.' or ' spotted (complete).'
                            SessionSendChatMessage(chat.FindClients(), {
                                from = army.nickname, to = 'allies', text = 'Enemy ' .. name .. suffix,
                                Chat = true, Identifier = 'Chat',
                            })
                        end
                    end
                end
            end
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
