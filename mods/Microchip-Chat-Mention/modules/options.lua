local UI = import('/lua/ui/uiutil.lua')
local L = import('/lua/maui/layouthelpers.lua')
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local Edit = import('/lua/maui/edit.lua').Edit
local Popup = import('/lua/ui/controls/popups/popup.lua').Popup
local Mention = import('/mods/Microchip-Chat-Mention/modules/mentions.lua')
local Matching = import('/mods/Microchip-Chat-Mention/modules/matching.lua')
local window

function Open(parent)
    if window and not IsDestroyed(window) then return window end
    parent = parent or GetFrame(0)
    local root = Group(parent)
    root.Width:Set(L.ScaleNumber(620)); root.Height:Set(L.ScaleNumber(514))
    local bg = Bitmap(root); bg:SetSolidColor('ff0c1520')
    L.FillParent(bg, root); bg:DisableHitTest()
    local popup = Popup(parent, root)
    window = popup
    local oldClosed = popup.OnClosed
    local testing
    popup.OnClosed = function(self)
        if testing then Mention.TestMic(nil) end
        window = nil; oldClosed(self)
    end
    local commandPage = Group(root)
    commandPage:Hide()
    local popupPage, speechPage, namesPage = Group(root), Group(root), Group(root)
    -- The pages overlap Save and Close. Only their child controls should take clicks.
    for _, page in ipairs({popupPage, speechPage, namesPage, commandPage}) do
        L.FillParent(page, root)
        page:DisableHitTest()
    end
    speechPage:Hide()
    namesPage:Hide()
    local panel = popupPage
    local function Text(value, size, x, y, color)
        local t = UI.CreateText(panel, value, size, UI.bodyFont)
        t:SetColor(color or 'ffeaf2fa'); L.AtLeftTopIn(t, panel, x, y); t:DisableHitTest()
        return t
    end
    local function Input(value, x, y, width, limit)
        local e = Edit(panel)
        e.Width:Set(L.ScaleNumber(width)); e.Height:Set(L.ScaleNumber(28))
        L.AtLeftTopIn(e, panel, x, y)
        UI.SetupEditStd(e, 'ffeaf2fa', 'ff182635', 'ff000000', 'ff59e0cf', UI.bodyFont, 16, limit)
        e:SetText(value)
        return e
    end
    local function Button(value, x, y, click)
        local b = UI.CreateButtonWithDropshadow(panel, '/BUTTON/medium/', value)
        L.AtLeftTopIn(b, panel, x, y); b.OnClick = click
        return b
    end
    local config = Mention.Settings()
    Text('Popups', 22, 22, 15, 'ff59e0cf')
    Text('Player name is detected automatically. Nicknames are additional matches.', 13, 22, 53)
    Text('Your player name: ' .. (Mention.PlayerName() ~= '' and Mention.PlayerName() or '(available in game)'), 14, 22, 83)
    Text('Nicknames (separate with commas)', 15, 22, 120)
    local names = Input(config.nicknames, 22, 147, 566, 256)
    Text('Display time in seconds (1-120)', 15, 22, 192)
    local seconds = Input(tostring(config.seconds), 395, 187, 85, 3)
    Text('Message font size (12-32)', 15, 22, 232)
    local fontSize = Input(tostring(config.fontSize), 395, 227, 85, 2)
    local sample = Text('Aa - message text preview', config.fontSize, 22, 266, 'ff59e0cf')
    fontSize.OnTextChanged = function()
        local size = tonumber(fontSize:GetText())
        if size and size == math.floor(size) and size >= 12 and size <= 32 then
            sample:SetFont(UI.bodyFont, size)
        end
    end
    local preview
    local function FontStep(label, x, delta)
        local button = Bitmap(panel); button:SetSolidColor('ff263b4b')
        button.Width:Set(L.ScaleNumber(28)); button.Height:Set(L.ScaleNumber(28))
        L.AtLeftTopIn(button, panel, x, 227)
        local mark = UI.CreateText(button, label, 18, UI.bodyFont)
        mark:SetColor('ff59e0cf'); L.AtCenterIn(mark, button); mark:DisableHitTest()
        button.HandleEvent = function(self, event)
            if event.Type == 'ButtonPress' then
                local size = tonumber(fontSize:GetText()) or config.fontSize
                fontSize:SetText(tostring(math.max(12, math.min(32, math.floor(size) + delta))))
                if preview then preview() end
                return true
            end
            return false
        end
    end
    FontStep('-', 351, -1)
    FontStep('+', 496, 1)
    local function Check(label, y, initial)
        local checked = initial
        local box = Bitmap(panel); box:SetSolidColor('ff263b4b')
        box.Width:Set(L.ScaleNumber(23)); box.Height:Set(L.ScaleNumber(23))
        L.AtLeftTopIn(box, panel, 22, y)
        local mark = UI.CreateText(box, checked and 'X' or '', 17, UI.bodyFont)
        mark:SetColor('ff59e0cf'); L.AtCenterIn(mark, box); mark:DisableHitTest()
        Text(label, 15, 57, y + 1)
        box.HandleEvent = function(self, event)
            if event.Type == 'ButtonPress' then
                checked = not checked; mark:SetText(checked and 'X' or ''); return true
            end
            return false
        end
        return function() return checked end
    end
    local enabled = Check('Enable chat popups', 320, config.enabled)
    local showAll = Check('Show all incoming chat in popups', 348, config.showAll)
    local simulation = Check('Simulation mode - local test every 10 seconds', 376, config.simulation)
    local sound = Check('Play notification sound when a message pops up', 404, config.sound)
    local status
    local supported = rawget(_G, 'MicrochipSpeak') and rawget(_G, 'MicrochipSpeechVoices')
    local popupHint = 'Test Popup is immediate. Save to keep changes for incoming messages.'
    local namesHint = 'Save keeps player voices and pronunciations. Close discards edits.'
    local function ShowPopups()
        commandPage:Hide()
        speechPage:Hide(); namesPage:Hide(); popupPage:Show()
        status:SetText(popupHint)
    end
    local function ShowSpeech()
        commandPage:Hide()
        popupPage:Hide(); namesPage:Hide(); speechPage:Show()
        status:SetText(rawget(_G, 'MicrochipDiscordMic') and 'Start DJ Discord Mic first. Your voice channel can hear team chat. Save to apply.'
            or 'Discord speech requires the updated Windows FAF RE client and DJ Discord Mic.')
    end
    local function ShowNames()
        commandPage:Hide()
        popupPage:Hide(); speechPage:Hide(); namesPage:Show()
        status:SetText(namesHint)
    end
    local function ShowCommands()
        popupPage:Hide(); speechPage:Hide(); namesPage:Hide(); commandPage:Show()
        status:SetText(rawget(_G, 'MicrochipDictation') and 'Say Reply, Team, All chat or Message followed by a player name.'
            or 'Requires the updated Windows FAF RE client and the local voice helper.')
    end
    Button('Commands', 128, 8, ShowCommands)
    Button('Speech', 286, 8, ShowSpeech)
    Button('Names', 445, 8, ShowNames)
    Button('Test Popup', 10, 462, function() preview() end)

    panel = speechPage
    Text('Speech', 22, 22, 15, 'ff59e0cf')
    Button('Commands', 128, 8, ShowCommands)
    Button('Popups', 286, 8, ShowPopups)
    Button('Names', 445, 8, ShowNames)
    Text('Read chat in live games and replays, even when popups are off.', 13, 22, 55)
    local speech = Check('Read incoming messages aloud', 83, config.speech)
    local speakNames = Check('Say names when the speaker changes', 114, config.speakNames)

    local Combo = import('/lua/ui/controls/combo.lua').Combo
    local function Choice(label, y, items, selected)
        Text(label, 15, 22, y + 5)
        local combo = Combo(panel, 14, 5)
        combo.Width:Set(L.ScaleNumber(394))
        L.AtLeftTopIn(combo, panel, 190, y)
        if items then combo:AddItems(items, selected) end
        return combo
    end
    local modes = {'all', 'allies', 'mentions'}
    local mode = Choice('Messages', 145, {'All incoming chat', 'Team chat only', 'Mentions only'},
        config.speechMode == 'allies' and 2 or config.speechMode == 'mentions' and 3 or 1)
    local available = Mention.KokoroAvailable()
    local engine = Choice('Engine', 185, {available and 'Kokoro AI' or 'Kokoro AI (unavailable)', 'Windows'},
        config.speechEngine == 'windows' and 2 or 1)
    local kokoroNames, selected = {}, 1
    for index, entry in ipairs(Matching.KokoroVoices) do
        table.insert(kokoroNames, entry.name)
        if entry.key == config.kokoroVoice then selected = index end
    end
    local kokoro = Choice('Kokoro voice', 225, kokoroNames, selected)
    local voices = {'Windows default'}
    for _, name in ipairs(supported and MicrochipSpeechVoices() or {}) do table.insert(voices, name) end
    local voice = Choice('Windows voice', 265, voices, voices[config.voice + 1] and config.voice + 1 or 1)
    local IntegerSlider = import('/lua/maui/slider.lua').IntegerSlider
    local function Slider(label, y, low, high, initial)
        Text(label, 15, 22, y)
        local slider = IntegerSlider(panel, false, low, high, 1)
        L.AtLeftTopIn(slider, panel, 190, y)
        local value = Text('', 15, 525, y, 'ff59e0cf')
        slider.OnValueChanged = function(self, n) value:SetText(tostring(n)) end
        slider:SetValue(initial)
        return slider
    end
    local volume = Slider('Volume', 311, 0, 100, config.volume)
    local rate = Slider('Speed', 347, -10, 10, config.rate)
    local discordMic = Check('Speak my public and team chat through DJ Discord Mic', 383, config.discordMic)
    local monitor = Check('Hear my Discord speech on this PC', 412, config.discordMonitor)
    local function VoiceSettings()
        return {
            speechEngine = engine:GetItem() == 2 and 'windows' or 'kokoro',
            kokoroVoice = Matching.KokoroVoices[kokoro:GetItem()].key,
            voice = supported and voice:GetItem() - 1 or config.voice,
            volume = volume:GetValue(), rate = rate:GetValue(),
        }
    end
    if supported then
        Button('Test voice', 10, 462, function()
            local ok = Mention.Speak('Teammate says, can you cover the north side?', VoiceSettings())
            status:SetText(ok and 'Voice test requested.' or 'Voice unavailable or busy. Try another voice.')
        end)
    end

    panel = namesPage
    Text('Names', 22, 22, 15, 'ff59e0cf')
    Button('Commands', 128, 8, ShowCommands)
    Button('Popups', 286, 8, ShowPopups)
    Button('Speech', 445, 8, ShowSpeech)
    Text('Pick a current or saved player, or type a name below.', 14, 22, 55)
    local players = Choice('Choose player', 86)
    Text('Player name', 15, 22, 140)
    local playerName = Input('', 22, 164, 566, 64)
    Text('Say it like', 15, 22, 207)
    local sayAs = Input('', 22, 231, 566, 80)
    local playerVoices = {'Use Speech settings'}
    for _, name in ipairs(kokoroNames) do table.insert(playerVoices, name) end
    local playerVoice = Choice('Kokoro voice', 271)
    local function SelectedVoice()
        local entry = Matching.KokoroVoices[playerVoice:GetItem() - 1]
        return entry and entry.key
    end
    Text('Leave Say it like blank to keep the original name.', 14, 22, 377)
    Text(available and 'This voice reads messages sent by this player in games and replays.'
        or 'Kokoro is unavailable. Windows speech will be used if available.', 14, 22, 402)

    local pronunciations = Matching.CopyPronunciations(config.pronunciations)
    local roster = {}
    local function RefreshPlayers(selectName)
        local byKey = {}
        for _, army in pairs((GetArmiesTable() or {}).armiesTable or {}) do
            if army.human and not army.civilian and army.nickname and army.nickname ~= '' then
                byKey[string.lower(army.nickname)] = army.nickname
            end
        end
        for key, entry in pairs(pronunciations) do byKey[key] = entry.name end
        roster = {}
        for _, name in pairs(byKey) do table.insert(roster, name) end
        table.sort(roster, function(a, b) return string.lower(a) < string.lower(b) end)
        table.insert(roster, 1, '')
        local items, index = {'Type a name below'}, 1
        for i, name in ipairs(roster) do
            if i > 1 then
                local key = string.lower(name)
                items[i] = name .. (pronunciations[key] and '  (mapped)' or '')
                if key == string.lower(selectName) then index = i end
            end
        end
        players:ClearItems()
        players:AddItems(items, index)
    end
    local function FillName(name)
        local entry = pronunciations[string.lower(name)]
        playerName:SetText(name)
        sayAs:SetText(entry and entry.say or '')
        local index = 1
        for i, choice in ipairs(Matching.KokoroVoices) do
            if entry and choice.key == entry.kokoroVoice then index = i + 1 end
        end
        playerVoice:ClearItems()
        playerVoice:AddItems(playerVoices, index)
    end
    local function KeepPair()
        local name, say = Matching.Trim(playerName:GetText()), Matching.Trim(sayAs:GetText())
        if name == '' then return false end
        local key, selectedVoice = string.lower(name), SelectedVoice()
        if say == '' and not selectedVoice then
            if not pronunciations[key] or not pronunciations[key].kokoroVoice then return false end
            pronunciations[key] = nil
            return true
        end
        pronunciations[key] = {name = name, say = say ~= '' and say or nil, kokoroVoice = selectedVoice}
        return true
    end
    RefreshPlayers('')
    FillName('')
    players.OnClick = function(self, index)
        local name = roster[index] or ''
        if KeepPair() then RefreshPlayers(name) end
        FillName(name)
        status:SetText(namesHint)
    end
    Button('Add another', 10, 323, function()
        if not KeepPair() then
            status:SetText('Enter a name and choose a voice or pronunciation first.')
            return
        end
        RefreshPlayers('')
        FillName('')
        status:SetText('Added to the list. Save to keep your changes.')
    end)
    Button('Remove', 204, 323, function()
        local key = string.lower(Matching.Trim(playerName:GetText()))
        if not pronunciations[key] then
            status:SetText('Choose a mapped player to remove their mapping.')
            return
        end
        pronunciations[key] = nil
        RefreshPlayers('')
        FillName('')
        status:SetText('Removed from the list. Save to keep your changes.')
    end)
    if supported then
        Button('Test name', 10, 462, function()
            local say = Matching.Trim(sayAs:GetText())
            if say == '' then say = Matching.Trim(playerName:GetText()) end
            if say == '' then status:SetText('Choose or enter a name to test.'); return end
            local selectedVoice = SelectedVoice()
            if selectedVoice then say = say .. ' says, can you send some air support?' end
            local ok = Mention.Speak(say, VoiceSettings(), selectedVoice)
            status:SetText(ok and 'Testing the name with your selected voice.' or 'Voice unavailable or busy.')
        end)
    end

    panel = commandPage
    Text('Voice', 22, 22, 15, 'ff59e0cf')
    Button('Popups', 128, 8, ShowPopups)
    Button('Speech', 286, 8, ShowSpeech)
    Button('Names', 445, 8, ShowNames)
    local enabledVoice = Check('Enable offline voice commands in live games', 60, config.commands)
    local activation = Choice('Activation', 94, {'Push to talk', 'Wake word (listens while focused)', 'Popup replies only'}, config.activation)
    local key = Choice('Hold to talk', 134, {'Mouse 4', 'Mouse 5', 'F8', 'F9', 'F10', 'Right Ctrl'}, config.talkKey)
    local channel = Choice('Default chat', 174, {'Allies', 'All chat (preview required)'}, config.defaultChat == 'all' and 2 or 1)
    Text('Wake word', 15, 22, 224)
    local wake = Input(config.wakeWord, 190, 219, 180, 20)
    Text('Input ID', 15, 392, 224)
    local device = Input(config.inputID, 479, 219, 100, 3)
    Text('Blank input uses Windows default. The helper installer lists input IDs.', 13, 22, 255)
    local quick = Check('Send clear team commands immediately after dictation', 286, config.quickSend)
    local read = Check('Read drafts aloud before sending (always preview)', 319, config.readDraft)
    local words = Check('Use FAF shorthand for common unit and tech names', 352, config.fafWords)
    local micSound = Check('Play a sound when recording starts', 382, config.micSound)
    local sentSound = Check('Play a sound when sending a voice message', 411, config.sentSound)
    local function Commands(draft)
        local word, id = string.lower(Matching.Trim(wake:GetText())), Matching.Trim(device:GetText())
        if not string.find(word, '^[a-z][a-z]+$') or not string.find(id, '^%d*$') then
            ShowCommands(); status:SetText('Use one English wake word and a numeric or blank input ID.')
            return nil
        end
        draft.commands, draft.activation, draft.talkKey = enabledVoice(), activation:GetItem(), key:GetItem()
        draft.wakeWord, draft.inputID = word, id
        draft.defaultChat = channel:GetItem() == 2 and 'all' or 'allies'
        draft.quickSend, draft.readDraft, draft.fafWords = quick(), read(), words()
        draft.micSound, draft.sentSound = micSound(), sentSound()
        return draft
    end
    Button('Test mic', 10, 462, function()
        local draft = Commands({})
        if not draft then return end
        if not rawget(_G, 'MicrochipDictation') or SessionIsReplay() or IsObserver() then
            status:SetText('Test in a live game with the updated Windows client.'); return
        end
        testing = true
        Mention.TestMic(draft)
        status:SetText('Test only. No message will be sent. Save or close to resume.')
    end)

    panel = root
    status = Text(popupHint, 12, 22, 439, 'ff9fb1c2')
    local function Draft()
        local value = tonumber(seconds:GetText())
        if not value or value ~= math.floor(value) or value < 1 or value > 120 then
            ShowPopups()
            status:SetText('Enter a whole number of seconds from 1 to 120.'); return nil
        end
        local size = tonumber(fontSize:GetText())
        if not size or size ~= math.floor(size) or size < 12 or size > 32 then
            ShowPopups()
            status:SetText('Enter a whole font size from 12 to 32.'); return nil
        end
        local draft = VoiceSettings()
        local hasName = Matching.Trim(playerName:GetText()) ~= ''
        if (hasName and not KeepPair()) or
            (not hasName and (Matching.Trim(sayAs:GetText()) ~= '' or SelectedVoice())) then
            ShowNames()
            status:SetText(hasName and 'Choose a voice or enter a pronunciation.'
                or 'Enter a player name for this mapping.')
            return nil
        end
        draft.pronunciations = pronunciations
        draft.enabled, draft.showAll = enabled(), showAll()
        draft.seconds, draft.nicknames, draft.fontSize = value, names:GetText(), size
        draft.simulation, draft.sound = simulation(), sound()
        draft.discordMic = discordMic()
        draft.discordMonitor = monitor()
        draft.speech, draft.speechMode, draft.speakNames = speech(), modes[mode:GetItem()], speakNames()
        return Commands(draft)
    end
    preview = function()
        local draft = Draft()
        if draft then import('/mods/Microchip-Chat-Mention/modules/popup.lua').Preview({
            matched = true, sender = 'Teammate', channel = 'ALLIES', seconds = draft.seconds,
            fontSize = draft.fontSize, sound = draft.sound,
            text = (Mention.PlayerName() ~= '' and Mention.PlayerName() or 'Microchip') .. ', can you cover the north side?',
        }) end
    end
    Button('Save', 204, 462, function()
        local draft = Draft()
        if draft then testing = false; Mention.Save(draft); popup:Close() end
    end)
    Button('Close', 398, 462, function() popup:Close() end)
    return popup
end
