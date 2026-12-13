-- Pure matching logic; use literal searches so punctuation in names is safe.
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
        voice = Integer(value.voice, 0, 0, 255),
        volume = Integer(value.volume, 80, 0, 100),
        rate = Integer(value.rate, 0, -10, 10),
    }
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
