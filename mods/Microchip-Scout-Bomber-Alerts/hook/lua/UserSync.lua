local PreviousOnSync = OnSync
function OnSync()
    local sightings = Sync.MicrochipScoutBombers
    PreviousOnSync()
    if not sightings or SessionIsReplay() or IsObserver() then return end

    local focus = GetFocusArmy()
    local ping = import('/lua/ui/game/ping.lua')
    local chat = import('/lua/ui/game/chat/ChatController.lua')
    for _, sighting in ipairs(sightings) do
        if sighting.army == focus and focus == ping.OriginalFocusArmy then
            local message = sighting.stage == 'building' and 'Scout: enemy strategic bomber under construction.'
                or 'Scout: completed enemy strategic bomber spotted.'
            local data = table.merged(ping.PingTypes.attack, {Owner = focus - 1, Location = sighting.position})
            SimCallback({Func = 'SpawnPing', Args = data}, false)
            SessionSendChatMessage(chat.FindClients(), {
                from = GetArmiesTable().armiesTable[focus].nickname,
                to = 'allies', text = message, Chat = true, Identifier = 'Chat',
            })
        end
    end
end
