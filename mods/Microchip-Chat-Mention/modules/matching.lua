-- Pure matching logic; use literal searches so punctuation in names is safe.
-- Older FAF RE builds can only request the original four voices.
local keys = rawget(_G, 'MicrochipKokoroVoices') and MicrochipKokoroVoices()
    or {'af_heart', 'bf_emma', 'af_bella', 'am_michael'}
KokoroVoices = {}
for _, key in ipairs(keys) do
    local region = string.sub(key, 1, 1) == 'b' and 'UK' or 'US'
    local gender = string.sub(key, 2, 2) == 'f' and 'female' or 'male'
    local name = string.upper(string.sub(key, 4, 4)) .. string.sub(key, 5)
    table.insert(KokoroVoices, {key = key, name = name .. ' (' .. region .. ', ' .. gender .. ')'})
end

local function KokoroVoice(key)
    for _, voice in ipairs(KokoroVoices) do
        if voice.key == key then return key end
    end
    return nil
end

function Trim(text)
    if type(text) ~= 'string' then return '' end
    return (string.gsub(string.gsub(text, '^%s+', ''), '%s+$', ''))
end

-- A separate copy lets the Names page edit multiple entries and discard them all on Close.
function CopyPronunciations(entries)
    local result = {}
    if type(entries) == 'table' then
        for _, entry in pairs(entries) do
            if type(entry) == 'table' then
                local name, say = Trim(entry.name), Trim(entry.say)
                local voice = KokoroVoice(entry.kokoroVoice)
                if name ~= '' and (say ~= '' or voice) then
                    result[string.lower(name)] = {name = name, say = say ~= '' and say or nil, kokoroVoice = voice}
                end
            end
        end
    end
    return result
end

local function Integer(value, fallback, low, high)
    local n = tonumber(value)
    if not n or n ~= n then return fallback end
    return math.max(low, math.min(high, math.floor(n)))
end

function Normalize(value)
    value = type(value) == 'table' and value or {}
    return {
        enabled = value.enabled ~= false,
        showAll = value.showAll == true,
        nicknames = type(value.nicknames) == 'string' and string.sub(value.nicknames, 1, 256) or '',
        seconds = Integer(value.seconds, 10, 1, 120),
        simulation = value.simulation == true,
        sound = value.sound == true,
        fontSize = Integer(value.fontSize, 17, 12, 32),
        commands = value.commands == true,
        micSound = value.micSound == true,
        sentSound = value.sentSound == true,
        activation = Integer(value.activation, 1, 1, 3),
        talkKey = Integer(value.talkKey, 1, 1, 6),
        wakeWord = type(value.wakeWord) == 'string' and string.find(value.wakeWord, '^%a%a+$')
            and string.lower(string.sub(value.wakeWord, 1, 20)) or 'commander',
        inputID = type(value.inputID) == 'string' and string.find(value.inputID, '^%d+$')
            and string.sub(value.inputID, 1, 3) or '',
        quickSend = value.quickSend == true,
        defaultChat = value.defaultChat == 'all' and 'all' or 'allies',
        readDraft = value.readDraft == true,
        fafWords = value.fafWords ~= false,
        discordMic = value.discordMic == true,
        discordMonitor = value.discordMonitor == true,
        speech = value.speech == true,
        speechMode = (value.speechMode == 'allies' or value.speechMode == 'mentions') and value.speechMode or 'all',
        speakNames = value.speakNames ~= false,
        pronunciations = CopyPronunciations(value.pronunciations),
        speechEngine = value.speechEngine == 'windows' and 'windows' or 'kokoro',
        kokoroVoice = KokoroVoice(value.kokoroVoice) or 'af_heart',
        voice = Integer(value.voice, 0, 0, 255),
        volume = Integer(value.volume, 80, 0, 100),
        rate = Integer(value.rate, 0, -10, 10),
    }
end

local spokenWords = {
    t1='tech one', t2='tech two', t3='tech three', t4='tech four',
    acu='commander', sacu='support commander', mex='mass extractor', mexes='mass extractors',
    aa='anti air', asf='air superiority fighter', asfs='air superiority fighters',
    strat='strategic bomber', strats='strategic bombers', inc='incoming',
    pls='please', plz='please', gg='good game', glhf='good luck, have fun',
}

-- Speak whole words only. Keep contractions, player handles and the original chat intact.
local function Expand(text, requests)
    local expanded = string.gsub(text, "[%w_'\128-\255]+", function(word)
        local key = string.lower(word)
        if key == 'e' and requests and requests.Energy then return 'energy' end
        if key == 'm' and requests and requests.Mass then return 'mass' end
        return spokenWords[key] or word
    end)
    return expanded
end

local function Word(char)
    return char ~= '' and (string.find(char, '[%w_]') ~= nil or string.byte(char) >= 128)
end

local function FindName(text, name, start)
    if name == '' then return false end
    start = start or 1
    while true do
        local first, last = string.find(text, name, start, true)
        if not first then return false end
        local before, after = string.sub(text, first - 1, first - 1), string.sub(text, last + 1, last + 1)
        if (not Word(string.sub(name, 1, 1)) or not Word(before))
            and (not Word(string.sub(name, -1)) or not Word(after)) then return first, last end
        start = last + 1
    end
end

-- Match against the original message. Never expand shorthand inside a chosen pronunciation
-- or run a replacement through the other player's rule.
function SpokenText(text, requests, pronunciations)
    if not pronunciations or not next(pronunciations) then return Expand(text, requests) end
    local lower, matches = string.lower(text), {}
    for key, entry in pairs(pronunciations) do
        local first, last
        if entry.say then first, last = FindName(lower, key) end
        while first do
            if not matches[first] or matches[first].last < last then
                matches[first] = {last = last, say = entry.say}
            end
            first, last = FindName(lower, key, last + 1)
        end
    end
    if not next(matches) then return Expand(text, requests) end
    local parts, start = {}, 1
    for i = 1, string.len(text) do
        local match = matches[i]
        if match and i >= start then
            local before = i - 1
            if string.sub(text, before, before) == '@' then before = before - 1 end
            table.insert(parts, Expand(string.sub(text, start, before), requests))
            table.insert(parts, match.say)
            start = match.last + 1
        end
    end
    table.insert(parts, Expand(string.sub(text, start), requests))
    return table.concat(parts)
end

function Match(text, playerName, nicknames)
    if type(text) ~= 'string' then return false end
    text = string.lower(text)
    if type(playerName) == 'string' and FindName(text, string.lower(playerName)) then return playerName end
    for name in string.gfind(nicknames or '', '[^,;\n]+') do
        name = string.gsub(string.gsub(name, '^%s+', ''), '%s+$', '')
        if FindName(text, string.lower(name)) then return name end
    end
    return false
end
