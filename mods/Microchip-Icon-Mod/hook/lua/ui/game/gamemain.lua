-- Restore after the world view and other UI mods have initialised.
local previousFirstUpdate = OnFirstUpdate
function OnFirstUpdate()
    local result = previousFirstUpdate()
    local settings = import('/mods/Microchip-Icon-Mod/modules/scales.lua')
    local ok, message = settings.Apply(settings.Load(), false)
    if not ok then WARN('Microchip Icon Mod: ' .. message) end
    return result
end
