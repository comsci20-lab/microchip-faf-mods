-- Pure matching logic; use literal searches so punctuation in names is safe.
KokoroVoices = {
    {key = 'af_heart', name = 'Heart (US)'},
    {key = 'bf_emma', name = 'Emma (UK)'},
    {key = 'af_bella', name = 'Bella (US)'},
    {key = 'am_michael', name = 'Michael (US)'},
}

local function KokoroVoice(key)
    for _, voice in ipairs(KokoroVoices) do
        if voice.key == key then return key end
    end
    return KokoroVoices[1].key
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
        speech = value.speech == true,
        speechMode = (value.speechMode == 'allies' or value.speechMode == 'mentions') and value.speechMode or 'all',
        speakNames = value.speakNames ~= false,
        speechEngine = value.speechEngine == 'windows' and 'windows' or 'kokoro',
        kokoroVoice = KokoroVoice(value.kokoroVoice),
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
function SpokenText(text, requests)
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

local function Contains(text, name)
    if name == '' then return false end
    local start = 1
    while true do
        local first, last = string.find(text, name, start, true)
        if not first then return false end
        local before, after = string.sub(text, first - 1, first - 1), string.sub(text, last + 1, last + 1)
        if (not Word(string.sub(name, 1, 1)) or not Word(before))
            and (not Word(string.sub(name, -1)) or not Word(after)) then return true end
        start = last + 1
    end
end

function Match(text, playerName, nicknames)
    if type(text) ~= 'string' then return false end
    text = string.lower(text)
    if type(playerName) == 'string' and Contains(text, string.lower(playerName)) then return playerName end
    for name in string.gfind(nicknames or '', '[^,;\n]+') do
        name = string.gsub(string.gsub(name, '^%s+', ''), '%s+$', '')
        if Contains(text, string.lower(name)) then return name end
    end
    return false
end
