local Prefs = import('/lua/user/prefs.lua')
local Matching = import('/mods/Microchip-Chat-Mention/modules/matching.lua')
local Requests = import('/mods/Microchip-Chat-Mention/modules/requests.lua')
local settings
local recent = {}
local timer, nextSimulation
local batch, deadline
local batchSeconds, batchLimit = 5, 20
local omitted = 0
local speechGeneration = 0
local maxPopupSpeechAge = 35
local lastSpokenSender, voice

local function StopSpeech()
    speechGeneration = speechGeneration + 1
    lastSpokenSender = nil
    if rawget(_G, 'MicrochipStopSpeech') then MicrochipStopSpeech() end
end

local function FlushDue(now)
    if deadline and now >= deadline then
        local ready = batch
        local count = omitted
        batch, deadline, omitted = nil, nil, 0
        import('/mods/Microchip-Chat-Mention/modules/popup.lua').PushBatch(ready, count)
    end
end

function Settings()
    if not settings then settings = Matching.Normalize(Prefs.GetFromCurrentProfile('microchip_chat_mention')) end
    return settings
end

-- Only speech-enabled replays need to keep watching for seeks between messages.
local function UpdateTimer()
    if not timer or IsDestroyed(timer) then return end
    local config = Settings()
    local replaySpeech = config.speech and SessionIsReplay() and rawget(_G, 'MicrochipSpeak') ~= nil
    timer:SetNeedsFrameUpdate(voice ~= nil or deadline ~= nil or (config.enabled and config.simulation) or replaySpeech)
end

local function SetVoice(config, test)
    if voice then
        voice.Stop()
        voice = nil
        -- Old reply buttons refer to the previous capture session.
        batch, deadline, omitted = nil, nil, 0
        import('/mods/Microchip-Chat-Mention/modules/popup.lua').Clear()
    end
    if (config.commands or test) and not SessionIsReplay() and timer and not IsDestroyed(timer) then
        voice = import('/mods/Microchip-Chat-Mention/modules/voice.lua')
        voice.Start(config, test)
    end
    UpdateTimer()
end

function TestMic(draft)
    SetVoice(draft and Matching.Normalize(draft) or Settings(), draft ~= nil)
end

function Save(value)
    settings = Matching.Normalize(value)
    Prefs.SetToCurrentProfile('microchip_chat_mention', settings)
    StopSpeech()
    SetVoice(settings)
    nextSimulation = nil
    if not settings.enabled then
        batch, deadline, omitted = nil, nil, 0
        import('/mods/Microchip-Chat-Mention/modules/popup.lua').Clear()
    end
    UpdateTimer()
end

function PlayerName()
    if SessionIsReplay() then
        -- The replay client is a synthetic observer named "Local", even in someone else's recording.
        local status = rawget(_G, 'FafOnline_Status') and FafOnline_Status()
        return status and status.signIn == 'signedin' and status.login or ''
    end
    for _, client in pairs(GetSessionClients() or {}) do
        if client['local'] and type(client.name) == 'string' then return client.name end
    end
    -- Never use the focus army: an observer may be watching another player.
    return ''
end

local seeking = false
local function ReplaySeeking()
    local active = rawget(_G, 'ReplaySeekProgress') and ReplaySeekProgress() ~= nil
    if active and not seeking then
        StopSpeech()
    end
    seeking = active
    return active
end

function KokoroAvailable()
    return rawget(_G, 'MicrochipKokoroSpeak') and rawget(_G, 'MicrochipKokoroAvailable')
        and MicrochipKokoroAvailable()
end

-- Test voice and incoming messages use the same settings. The engine handles fallback
-- after accepting a Kokoro request, so a busy queue must not trigger a second reading.
function Speak(text, config, playerVoice)
    if (playerVoice or config.speechEngine == 'kokoro') and KokoroAvailable() then
        return MicrochipKokoroSpeak(text, playerVoice or config.kokoroVoice, config.volume, config.rate, config.voice)
    end
    return rawget(_G, 'MicrochipSpeak') and MicrochipSpeak(text, config.voice, config.volume, config.rate)
end

function Receive(sender, message, entry)
    local config = Settings()
    local speech = config.speech and rawget(_G, 'MicrochipSpeak')
    if not config.enabled and not speech and not voice then return end
    if type(sender) ~= 'string' or sender == '' or type(message) ~= 'table' then return end
    if type(message.text) ~= 'string' or message.to == 'notify' then return end
    if entry.Camera or entry.Location or (entry.Type and entry.Type ~= 'Chat') then return end
    local player = PlayerName()
    if player ~= '' and string.lower(sender) == string.lower(player) then return end
    local matched = Matching.Match(message.text, player, config.nicknames)
    -- Replays deliver recorded player chat without a local participant. Skip catch-up during timeline jumps.
    local replay = SessionIsReplay()
    local speak = speech and (replay or player ~= '') and not (replay and ReplaySeeking()) and (config.speechMode == 'all'
        or (config.speechMode == 'allies' and message.to == 'allies')
        or (config.speechMode == 'mentions' and matched))
    local requested = (config.enabled or speak) and Requests.Detect(message.text)
    local requests = config.enabled and requested
    if requests and (message.Observer or not Requests.Eligible(entry.ArmyID, sender)) then requests = nil end
    local popup = config.enabled and (matched or config.showAll or requests)
    if not popup and not speak and not voice then return end
    local now = GetSystemTimeSeconds()
    for key, seen in pairs(recent) do if now - seen > 2 then recent[key] = nil end end
    local key = sender .. '\0' .. tostring(message.Id or message.text) .. '\0' .. tostring(message.to)
    if recent[key] then return end
    recent[key] = now
    local reply = voice and voice.Receive(sender, message, entry.ArmyID)
    local onDisplay
    if speak then
        -- The same line can arrive a second time without its sim ID.
        local spoken = 'speech\0' .. sender .. '\0' .. message.text .. '\0' .. tostring(message.to)
        if not recent[spoken] then
            recent[spoken] = now
            local login = string.lower(sender)
            local original = message.text
            local text = Matching.SpokenText(original, requested, config.pronunciations)
            -- Popups can wait behind spoken messages. Compare senders in playback order.
            local function ReadMessage()
                if voice and voice.Quiet() then return end
                local prefix = ''
                local mapping = config.pronunciations[login]
                local playerVoice = mapping and mapping.kokoroVoice
                if config.speakNames and login ~= lastSpokenSender then
                    prefix = (mapping and mapping.say or sender) .. ' says, '
                end
                local body = string.len(prefix) + string.len(text) > 2048 and original or text
                if Speak(prefix .. body, config, playerVoice) then
                    lastSpokenSender = login
                    if voice then voice.Spoken(prefix .. body, playerVoice) end
                end
            end
            if popup then
                -- A batch can wait behind another popup or span multiple pages.
                local generation = speechGeneration
                onDisplay = function()
                    if generation == speechGeneration and not (replay and ReplaySeeking())
                        and GetSystemTimeSeconds() - now <= maxPopupSpeechAge then
                        ReadMessage()
                    end
                end
            else
                ReadMessage()
            end
        end
    end
    if not popup then return end
    FlushDue(now)
    if not batch then
        batch, deadline = {}, now + batchSeconds
        UpdateTimer()
    elseif table.getn(batch) >= batchLimit then
        -- Drop the oldest ordinary message first. All messages stay in normal chat.
        omitted = omitted + 1
        local drop
        for i, item in ipairs(batch) do
            if not item.matched and not item.requests then drop = i; break end
        end
        if not drop and not matched and not requests then return end
        table.remove(batch, drop or 1)
    end
    table.insert(batch, {
        sender = sender, text = message.text, matched = matched, onDisplay = onDisplay,
        target = entry.ArmyID, requests = requests, reply = reply,
        channel = message.to == 'allies' and 'ALLIES' or (type(message.to) == 'number' and 'PRIVATE' or 'ALL'),
        seconds = config.seconds,
        sound = config.sound,
        fontSize = config.fontSize,
    })
end

function Start()
    if timer and not IsDestroyed(timer) then return end
    seeking = false
    if timer then batch, deadline, omitted, recent = nil, nil, 0, {} end
    nextSimulation = nil
    local frame = GetFrame(0)
    timer = import('/lua/maui/group.lua').Group(frame)
    -- Maui groups have circular default layout variables until both axes are
    -- anchored. Even a non-drawing timer must have a valid layout in the tree.
    timer.Width:Set(1); timer.Height:Set(1)
    timer.Left:Set(frame.Left); timer.Top:Set(frame.Top)
    timer:DisableHitTest()
    local onDestroy = timer.OnDestroy
    timer.OnDestroy = function(self)
        StopSpeech()
        if voice then voice.Stop(); voice = nil end
        if onDestroy then onDestroy(self) end
    end
    timer.OnFrame = function()
        if voice then voice.Tick() end
        local config = Settings()
        -- Stop a queued line even when the skipped section has no chat.
        if config.speech and SessionIsReplay() then ReplaySeeking() end
        local now = GetSystemTimeSeconds()
        if deadline and now >= deadline then FlushDue(now); UpdateTimer() end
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
    SetVoice(Settings())
end
