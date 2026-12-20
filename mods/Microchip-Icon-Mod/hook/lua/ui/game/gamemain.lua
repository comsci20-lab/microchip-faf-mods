-- Restore after the world view and other UI mods have initialised.
local previousFirstUpdate = OnFirstUpdate
function OnFirstUpdate()
    local result = previousFirstUpdate()
    local settings = import('/mods/Microchip-Icon-Mod/modules/scales.lua')
    if settings.HasIndividualScaling() then
        local ok, message = settings.Apply(settings.Load(), false)
        if not ok then WARN('Microchip Icon Mod: ' .. message) end
    end

    local keys = import('/lua/keymap/keymapper.lua').GetCurrentKeyMap()
    if not keys['Ctrl-Shift-I'] and not keys['Shift-Ctrl-I'] then
        IN_AddKeyMapTable({
            ['Ctrl-Shift-I'] = {
                action = 'UI_Lua import("/mods/Microchip-Icon-Mod/modules/panel.lua").Open()',
                category = 'ui',
            },
        })
    end
    return result
end
