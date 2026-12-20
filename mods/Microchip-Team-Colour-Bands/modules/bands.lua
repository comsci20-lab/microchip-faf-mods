-- Local display only: shades are applied on this PC and never sent to other players.
local Prefs = import('/lua/user/prefs.lua')

Allies = {'ffbaffbc', 'ff008759', 'ff65f000', 'ff00efac', 'ff72a020', 'ff19bc42', 'ffe0ff65', 'ff166623'}
Enemies = {'ffffb6bb', 'ffffbc00', 'ffff702e', 'ffff4199', 'ffff1515', 'ff8a345e', 'ffff887b', 'ffc9490e'}
Player = 'ff436eee'
Neutral = 'ffdeb887'

local active = false
local colours, named = {}, {}
local listeners = {}

function Settings()
    local s = Prefs.GetFromCurrentProfile('microchip_team_colour_bands') or {}
    if s.autoEnable == nil then s.autoEnable = true end
    if s.keepBlue == nil then s.keepBlue = true end
    if s.order ~= 'name' then s.order = 'slot' end
    return s
end

function SaveSettings(s)
    Prefs.SetToCurrentProfile('microchip_team_colour_bands', s)
end

-- Beyond 8 per side the list repeats, darkened slightly so neighbours still differ.
local function Pick(list, n)
    local base = list[math.mod(n - 1, table.getn(list)) + 1]
    local cycle = math.floor((n - 1) / table.getn(list))
    if cycle == 0 then return base end
    local factor = math.max(0.4, 1 - 0.18 * cycle)
    local out = 'ff'
    for i = 3, 7, 2 do
        out = out .. string.format('%02x', math.floor(tonumber(string.sub(base, i, i + 1), 16) * factor))
    end
    return out
end

-- Mix with white or black to reach a common perceived brightness per side.
-- Using the same blend for all three channels preserves the original hue.
local function TeamShade(colour, friendly)
    local rgb = string.sub(colour or '', -6)
    if not string.find(rgb, '^%x%x%x%x%x%x$') then rgb = '808080' end
    local r = tonumber(string.sub(rgb, 1, 2), 16)
    local g = tonumber(string.sub(rgb, 3, 4), 16)
    local b = tonumber(string.sub(rgb, 5, 6), 16)
    local brightness = 0.299 * r + 0.587 * g + 0.114 * b
    local target = friendly and 190 or 80
    local endpoint = brightness < target and 255 or 0
    local blend = (target - brightness) / (endpoint - brightness)
    local function Channel(value)
        return math.floor(value + (endpoint - value) * blend + 0.5)
    end
    return string.format('ff%02x%02x%02x', Channel(r), Channel(g), Channel(b))
end

-- Returns armyIndex -> 'aarrggbb' for every army.
function Calculate()
    local s = Settings()
    local armies = GetArmiesTable().armiesTable or {}
    local focus = GetFocusArmy()
    local allies, enemies, result = {}, {}, {}
    for index, army in armies do
        if index == focus then
            result[index] = s.lightDark and TeamShade(army.color, true) or (s.keepBlue and Player or Allies[1])
        elseif army.civilian or (focus > 0 and IsNeutral(focus, index)) then
            result[index] = Neutral
        elseif s.lightDark then
            result[index] = TeamShade(army.color, focus > 0 and IsAlly(focus, index))
        elseif focus > 0 and IsAlly(focus, index) then
            table.insert(allies, index)
        else
            table.insert(enemies, index)
        end
    end
    local function Sort(list)
        if s.order == 'name' then
            table.sort(list, function(a, b)
                return string.lower(tostring(armies[a].nickname or '')) < string.lower(tostring(armies[b].nickname or ''))
            end)
        else table.sort(list) end
    end
    Sort(allies); Sort(enemies)
    for n, index in allies do result[index] = Pick(Allies, s.keepBlue and n or n + 1) end
    for n, index in enemies do result[index] = Pick(Enemies, n) end
    return result
end

-- TeamColorMode wants one colour per army index, comma separated, starting at army 1.
function ModeString(map)
    local count = 0
    for index in map do if index > count then count = index end end
    local parts = {}
    for i = 1, count do table.insert(parts, string.lower(map[i] or Neutral)) end
    return table.concat(parts, ',')
end

function SetActive(on, map)
    active = on and true or false
    colours = active and (map or Calculate()) or {}
    -- Build the name index alongside each new palette, before listeners redraw.
    named = {}
    if active then
        for index, army in pairs(GetArmiesTable().armiesTable or {}) do
            if army.nickname and not named[army.nickname] then named[army.nickname] = colours[index] end
        end
    end
    for _, fn in ipairs(listeners) do pcall(fn, active) end
end

function IsActive() return active end

function ColourForArmy(index)
    return active and index and colours[index] or nil
end

function ColourForName(name)
    return named[name]
end

function OnChange(fn) table.insert(listeners, fn) end
