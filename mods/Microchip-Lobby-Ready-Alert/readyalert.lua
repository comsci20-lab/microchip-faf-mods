-- Only a seated player who is holding up another human needs a reminder.
function OthersReady(players, localID)
    if localID == nil then return false end
    local seated, others = false, false
    for _, player in players:pairs() do
        if player.Human then
            if tostring(player.OwnerID) == tostring(localID) then
                if player.Ready then return false end
                seated = true
            elseif not player.Ready then
                return false
            else
                others = true
            end
        end
    end
    return seated and others
end

-- getPlayers returns gameInfo.PlayerOptions (nil once the lobby closes); getLocalID your OwnerID.
-- Ignore quick ready/unready changes. Flash once, then repeat only the sound.
local HOLD = 1
local REPEAT_SECONDS = 2
function WatchLobby(getPlayers, getLocalID)
    local nextBeep, flashed = nil, false
    local players = getPlayers()
    while players do
        -- FAF temporarily flattens PlayerOptions during launch.
        if players.pairs and getLocalID and OthersReady(players, getLocalID()) then
            local now = GetSystemTimeSeconds()
            if not nextBeep then
                nextBeep = now + HOLD
            elseif now >= nextBeep then
                if not flashed then
                    ConExecute('SC_FlashGameWindow')
                    flashed = true
                end
                PlaySound(Sound({Bank = 'Interface', Cue = 'UI_Comm_UEF_In'}))
                nextBeep = now + REPEAT_SECONDS
            end
        else
            nextBeep, flashed = nil, false
        end
        WaitSeconds(0.25)
        players = getPlayers()
    end
end
