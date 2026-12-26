local Prefs = import('/lua/user/prefs.lua')
local key = 'microchip_audio_alert_seconds'
local cues = {}
local busyUntil = 0
local resources = { 'ENERGY', 'MASS' }
local states = { {}, {} }

function Delay()
    return math.max(1, math.min(60, math.floor(tonumber(Prefs.GetFromCurrentProfile(key)) or 5)))
end

function Save(seconds)
    Prefs.SetToCurrentProfile(key, seconds)
    SavePreferences()
end

function Play(index)
    local now = GetSystemTimeSeconds()
    if now < busyUntil then return false end
    if not cues[index] then
        local bank = 'MicrochipVoice0' .. index
        cues[index] = Sound({ Bank = bank, Cue = 'LowResource' })
    end
    PlaySound(cues[index])
    -- Allow a short gap after the longest clip (1.24 seconds).
    busyUntil = now + 1.55
    return true
end

function Update(totals)
    if not totals or not totals.stored or not totals.maxStorage then return end
    local now, delay = GetSystemTimeSeconds(), Delay()
    local nextState
    for i, resource in ipairs(resources) do
        local amount, capacity = totals.stored[resource], totals.maxStorage[resource]
        local state = states[i]
        local cue
        if amount and capacity and capacity > 0 and amount < capacity * 0.10 then
            cue = amount <= 0 and i + 2 or i
        end
        if cue ~= state.cue then
            state.cue = cue
            -- Escalate immediately. A trickle back above zero keeps the last cooldown.
            if not cue or (cue > 2 and state.spoken ~= cue) then state.last = nil end
        end
        if cue and (not state.last or now - state.last >= delay) then
            state.due = state.last and state.last + delay or state.due or now
            if not nextState or state.due < nextState.due then nextState = state end
        else
            state.due = nil
        end
    end
    -- Recheck storage every tick instead of queuing stale messages.
    if nextState and Play(nextState.cue) then
        nextState.last, nextState.due, nextState.spoken = now, nil, nextState.cue
    end
end
