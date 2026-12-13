local Prefs = import('/lua/user/prefs.lua')
local Matching = import('/mods/Microchip-Chat-Mention/modules/matching.lua')
local Requests = import('/mods/Microchip-Chat-Mention/modules/requests.lua')
local settings
local recent = {}
local timer, nextSimulation
local batch, deadline
local batchSeconds = 5

local function FlushDue(now)
    if deadline and now >= deadline then
        local ready = batch
        batch, deadline = nil, nil
        import('/mods/Microchip-Chat-Mention/modules/popup.lua').PushBatch(ready)
    end
end

function Settings()
    if not settings then settings = Matching.Normalize(Prefs.GetFromCurrentProfile('microchip_chat_mention')) end
    return settings
end

function Save(value)
    settings = Matching.Normalize(value)
    Prefs.SetToCurrentProfile('microchip_chat_mention', settings)
    nextSimulation = nil
    if not settings.enabled then
        batch, deadline = nil, nil
        import('/mods/Microchip-Chat-Mention/modules/popup.lua').Clear()
    end
end

function PlayerName()
    for _, client in pairs(GetSessionClients() or {}) do
        if client['local'] and type(client.name) == 'string' then return client.name end
    end
    -- Never use the focus army: an observer may be watching another player.
    return ''
end

function Receive(sender, message, entry)
    local config = Settings()
    if not config.enabled or type(sender) ~= 'string' or type(message) ~= 'table' then return end
    if type(message.text) ~= 'string' or message.to == 'notify' then return end
    if entry.Camera or entry.Location or (entry.Type and entry.Type ~= 'Chat') then return end
    local player = PlayerName()
    if player ~= '' and string.lower(sender) == string.lower(player) then return end
    local matched = Matching.Match(message.text, player, config.nicknames)
    local requests = Requests.Detect(message.text)
    if requests and (message.Observer or not Requests.Eligible(entry.ArmyID, sender)) then requests = nil end
    if not matched and not config.showAll and not requests then return end
    local now = GetSystemTimeSeconds()
    for key, seen in pairs(recent) do if now - seen > 2 then recent[key] = nil end end
    local key = sender .. '\0' .. tostring(message.Id or message.text) .. '\0' .. tostring(message.to)
    if recent[key] then return end
    recent[key] = now
    FlushDue(now)
    if not batch then batch, deadline = {}, now + batchSeconds end
    table.insert(batch, {
        sender = sender, text = message.text, matched = matched,
        showAll = config.showAll, target = entry.ArmyID, requests = requests,
        channel = message.to == 'allies' and 'ALLIES' or (type(message.to) == 'number' and 'PRIVATE' or 'ALL'),
        seconds = config.seconds,
        sound = config.sound,
        fontSize = config.fontSize,
    })
end

function Start()
    if timer and not IsDestroyed(timer) then return end
    if timer then batch, deadline, recent = nil, nil, {} end
    nextSimulation = nil
    local frame = GetFrame(0)
    timer = import('/lua/maui/group.lua').Group(frame)
    -- Maui groups have circular default layout variables until both axes are
    -- anchored. Even a non-drawing timer must have a valid layout in the tree.
    timer.Width:Set(1); timer.Height:Set(1)
    timer.Left:Set(frame.Left); timer.Top:Set(frame.Top)
    timer:DisableHitTest()
    timer:SetNeedsFrameUpdate(true)
    timer.OnFrame = function()
        local config = Settings()
        local now = GetSystemTimeSeconds()
        FlushDue(now)
        if not config.enabled or not config.simulation then nextSimulation = nil; return end
        if not nextSimulation then nextSimulation = now + 10 end
        if now < nextSimulation then return end
        nextSimulation = now + 10
        local player = PlayerName()
        if player == '' then player = 'Microchip' end
        -- Local UI only: never send test messages to the session or simulation.
        import('/mods/Microchip-Chat-Mention/modules/popup.lua').Push({
            matched = true, sender = 'Mention Test', channel = 'LOCAL TEST', seconds = config.seconds,
            text = player .. ', this is your 10-second mention test.',
            sound = config.sound, fontSize = config.fontSize,
        })
    end
end
