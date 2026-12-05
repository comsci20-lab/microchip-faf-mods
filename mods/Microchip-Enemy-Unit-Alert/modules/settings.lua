local prefs = import('/lua/user/prefs.lua')
local key = 'microchip_enemy_unit_alert'
local current

function ParseDelay(value)
    local seconds = tonumber(value)
    if seconds and seconds >= 0 and seconds <= 999999999 and seconds == math.floor(seconds) then
        return seconds
    end
end

function Settings()
    if not current then
        current = prefs.GetFromCurrentProfile(key) or {
            marker = false, ping = true, chat = true, units = {},
        }
        current.overallPingDelay = ParseDelay(current.overallPingDelay) or 10
        current.repeatDelay = ParseDelay(current.repeatDelay) or 5
        if current.enabled == nil then current.enabled = true end
    end
    return current
end

function Save(settings)
    prefs.SetToCurrentProfile(key, settings)
    current = settings
end

function Selected(settings, id, bp)
    if settings.units[id] ~= nil then return settings.units[id] end
    if settings.defaultBombers == false then return false end
    local strat, t3 = false, false
    for _, cat in ipairs(bp.Categories or {}) do
        if cat == 'STRATEGICBOMBER' then strat = true end
        if cat == 'TECH3' then t3 = true end
    end
    return strat and t3
end

function UnitName(bp, id)
    local name = (bp.General or {}).UnitName
    if not name or name == '' then name = bp.Description end
    return name and LOC(name) or id
end
