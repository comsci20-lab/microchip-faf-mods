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

local function OwnScoutRanges(focus)
    local ranges = {}
    import('/lua/ui/game/selection.lua').Hidden(function()
        ConExecute('UI_SelectByCategory AIR SCOUT')
        for _, unit in ipairs(GetSelectedUnits() or {}) do
            if unit:GetArmy() == focus and unit:IsInCategory('SCOUT') and unit:IsInCategory('AIR')
                and unit:GetFractionComplete() == 1 then
                local radius = (unit:GetBlueprint().Intel or {}).VisionRadius or 0
                table.insert(ranges, {center = unit:GetPosition(), radius = radius})
            end
        end
    end)
    return ranges
end

local function InScoutRange(position, ranges)
    for _, range in ipairs(ranges) do
        local dx = position[1] - range.center[1]
        local dz = position[3] - range.center[3]
        if dx * dx + dz * dz <= range.radius * range.radius then return true end
    end
    return false
end

local function Monitor(focus)
    local reported = {}
    local ping = import('/lua/ui/game/ping.lua')
    local chat = import('/lua/ui/game/chat/ChatController.lua')
    while GetFocusArmy() == focus and not IsObserver() do
        local settings = Config.Settings()
        if ping.OriginalFocusArmy == focus and (settings.marker or settings.ping or settings.chat) then
            local ranges
            for _, unit in ipairs(VisibleUnits()) do
                if not unit:IsDead() and not IsAlly(focus, unit:GetArmy()) and unit.GetFractionComplete
                    and Config.Selected(settings, unit:GetUnitId(), unit:GetBlueprint()) then
                    local id = unit:GetEntityId()
                    local stage = unit:GetFractionComplete() < 1 and 'building' or 'complete'
                    if reported[id] ~= stage then
                        ranges = ranges or OwnScoutRanges(focus)
                        local position = unit:GetPosition()
                        if InScoutRange(position, ranges) then
                            reported[id] = stage
                            local name = Config.UnitName(unit:GetBlueprint(), unit:GetUnitId())
                            local army = GetArmiesTable().armiesTable[focus]
                            if settings.marker then
                                local data = table.merged(ping.PingTypes.marker, {
                                    Owner = focus - 1, Location = position, Name = name, Color = army.color,
                                })
                                SimCallback({Func = 'SpawnPing', Args = data}, false)
                            end
                            if settings.ping then
                                local data = table.merged(ping.PingTypes.attack, {Owner = focus - 1, Location = position})
                                SimCallback({Func = 'SpawnPing', Args = data}, false)
                            end
                            if settings.chat then
                                local suffix = stage == 'building' and ' under construction.' or ' spotted (complete).'
                                SessionSendChatMessage(chat.FindClients(), {
                                    from = army.nickname, to = 'allies', text = 'Scout: enemy ' .. name .. suffix,
                                    Chat = true, Identifier = 'Chat',
                                })
                            end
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
