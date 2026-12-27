local Commands = import('/mods/Microchip-Chat-Mention/modules/commands.lua')
local Popup = import('/mods/Microchip-Chat-Mention/modules/popup.lua')
local history, config, pending, locked, clicked = {}
local running, listening, muted, test, ready, lastRead
local pollAt, hideAt, expires, startup

local function Live()
    if SessionIsReplay() or IsObserver() or SessionIsGameOver() or GetFocusArmy() < 1 then return false end
    local me = ((GetArmiesTable() or {}).armiesTable or {})[GetFocusArmy()]
    return me and not me.outOfGame
end

local function Notice(text)
    Popup.VoicePanel(text, '')
    hideAt = GetSystemTimeSeconds() + 4
end

local function Clear()
    listening, pending, clicked, locked, hideAt, expires = false, nil, nil, nil, nil, nil
    Popup.VoicePanel()
end

function Stop()
    if running then MicrochipDictation('stop') end
    running, ready, test, startup = false, false, false, nil
    Clear()
end

function Start(settings, microphoneTest)
    Stop()
    config, muted, history, lastRead = settings, false, {}, nil
    if not (config.commands or microphoneTest) then return end
    if not Live() then
        -- Army data may not have arrived when UMT first loads the UI.
        if not microphoneTest and not SessionIsReplay() then startup = GetSystemTimeSeconds() + 30 end
        return
    end
    if not rawget(_G, 'MicrochipDictation') then Notice('Voice commands need the updated Windows FAF RE client'); return end
    test = microphoneTest
    local mode = test and 3 or config.activation
    local options = mode .. ',' .. config.talkKey .. ',' .. config.inputID .. ',' .. config.wakeWord
    local state = MicrochipDictation('start:' .. options)
    if state ~= 'loading' then Notice(string.sub(state, 7)); return end
    running, pollAt = true, 0
    Notice('Loading local speech recognition...')
end

function Receive(sender, message, army)
    if not running or not ready or test or message.Observer then return end
    local id = message.to
    if type(id) == 'number' then
        if id ~= GetFocusArmy() or not army or army == GetFocusArmy() then return end
        id = army
    elseif id ~= 'allies' and id ~= 'all' then return end
    local item = {name=sender, id=id, text=message.text}
    table.insert(history, 1, item)
    history[4] = nil
    return item
end

function Quiet()
    return muted or listening
end

function Spoken(text, playerVoice)
    lastRead = {text=text, voice=playerVoice}
end

local function Say(text, playerVoice)
    if text then
        import('/mods/Microchip-Chat-Mention/modules/mentions.lua').Speak(text, config, playerVoice)
    end
end

local function Cancel()
    if running then MicrochipDictation('cancel') end
    Clear()
end

function Reply(item)
    if not running or not ready or not Live() or listening or pending or clicked then return end
    clicked = item
    if rawget(_G, 'MicrochipStopSpeech') then MicrochipStopSpeech() end
    MicrochipDictation('record')
end

local function Cue(name)
    pcall(function() PlaySound(Sound({Bank='Interface', Cue=name})) end)
end

local function Send()
    local draft = pending
    Clear()
    if not draft or test or not running or not Live() then return end
    if type(draft.id) == 'number' then
        local army = GetArmiesTable().armiesTable[draft.id]
        if not army or army.nickname ~= draft.name or army.outOfGame or draft.id == GetFocusArmy() then
            Notice('Private recipient unavailable. Message cancelled.')
            return
        end
    elseif draft.id ~= 'allies' and draft.id ~= 'all' then return end
    local chat = import('/lua/ui/game/chat/ChatController.lua')
    local model = import('/lua/ui/game/chat/ChatModel.lua').GetSingleton()
    local previous = model.Recipient()
    chat.SetRecipient(draft.id)
    local ok = model.Recipient() == draft.id and pcall(chat.SendDictated or chat.Send, draft.text, false)
    chat.SetRecipient(previous)
    if not ok then Notice('Could not send voice message')
    elseif config.sentSound then Cue('UI_Comm_UEF_In') end
end

local function Preview()
    local target = pending.id == 'all' and 'ALL CHAT' or pending.id == 'allies' and 'ALLIES'
        or ('PRIVATE  /  ' .. pending.name)
    Popup.VoicePanel('Review  /  ' .. target, pending.text, 'Send', Send, Cancel)
    expires = GetSystemTimeSeconds() + 25
    if config.readDraft then Say(target .. '. ' .. pending.text) end
end

local function Finish(text, confident)
    listening = false
    if test then
        Stop()
        Notice('Microphone test only  /  ' .. text)
        return
    end
    local result, err = Commands.Parse(text, config, locked, clicked ~= nil)
    clicked, locked = nil, nil
    if not result then Clear(); Notice(err); return end
    local action = result.action
    if action == 'send' and pending then
        if confident then Send() else Preview() end
        return
    end
    Clear()
    if action == 'mute' or action == 'unmute' then
        muted = action == 'mute'
        Notice(muted and 'Chat speech muted' or 'Chat speech enabled')
    elseif action == 'repeat' and lastRead then Say(lastRead.text, lastRead.voice)
    elseif action == 'last' or action == 'three' then
        if not history[1] then Notice('No recent chat'); return end
        local lines, playerVoice = {}
        for i = math.min(table.getn(history), action == 'last' and 1 or 3), 1, -1 do
            local mapping = config.pronunciations[string.lower(history[i].name)]
            local nextVoice = mapping and mapping.kokoroVoice
            if lines[1] and nextVoice ~= playerVoice then
                Say(table.concat(lines, '. '), playerVoice)
                lines = {}
            end
            playerVoice = nextVoice
            table.insert(lines, history[i].name .. ' says, ' .. history[i].text)
        end
        Say(table.concat(lines, '. '), playerVoice)
    elseif not action then
        pending = result
        if config.quickSend and confident and result.explicit and result.id == 'allies'
            and config.activation ~= 2 and not config.readDraft then Send()
        else Preview() end
    end
end

local function FinishCapture()
    MicrochipDictation('finish')
end

function Tick()
    local now = GetSystemTimeSeconds()
    if startup then
        if now > startup then startup = nil
        elseif Live() then Start(config) end
        return
    end
    if hideAt and now >= hideAt then hideAt = nil; Popup.VoicePanel() end
    if not running or now < pollAt then return end
    pollAt = now + 0.08
    if not Live() then Stop(); return end
    if expires and now >= expires then Cancel(); return end
    local event = MicrochipDictation('poll')
    if event == '' then return end
    local _, _, kind, text = string.find(event, '^(%a+)%s*(.*)$')
    if kind == 'error' then Stop(); Notice(text)
    elseif kind == 'ready' then
        ready = true
        if test then Reply(nil)
        else Notice(config.activation == 2 and ('Listening for ' .. config.wakeWord) or 'Voice chat ready') end
    elseif kind == 'blur' or kind == 'cancelled' then
        if test then Stop() else Clear() end
    elseif kind == 'wake' then
        locked = history[1]
    elseif kind == 'idle' then locked = nil
    elseif kind == 'begin' then
        if config.micSound then Cue('UI_Tab_Click_01') end
        if rawget(_G, 'MicrochipStopSpeech') then MicrochipStopSpeech() end
        locked, listening, hideAt, expires = clicked or history[1], true, nil, nil
        Popup.VoicePanel(test and 'Microphone test' or 'Listening...', clicked and ('Reply to ' .. clicked.name) or '',
            'Finish', FinishCapture, Cancel)
    elseif kind == 'level' and listening then
        Popup.VoiceLevel(tonumber(text) or 0)
    elseif kind == 'partial' and listening then
        Popup.VoicePanel('Listening...', text, 'Finish', FinishCapture, Cancel)
    elseif kind == 'processing' and listening then Popup.VoicePanel('Transcribing...', '', nil, nil, Cancel)
    elseif kind == 'empty' then
        if test then Stop() else Clear() end
        Notice('No clear speech detected. Try again.')
    elseif (kind == 'final' or kind == 'review') and (listening or config.activation == 2) then
        Finish(text, kind == 'final')
    end
end
