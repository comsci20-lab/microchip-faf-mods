local originalMicrochipCreateUI = CreateUI
function CreateUI(isReplay)
    originalMicrochipCreateUI(isReplay)
    if not isReplay and not SessionIsReplay() then
        import('/mods/Microchip-Evil-Stamp/modules/assignments.lua').Start()
    end
    -- keymapper may already be cached before UI mod hooks are available.
    IN_AddKeyMapTable({
        ['Ctrl-Shift-L'] = {
            action = 'UI_Lua import("/mods/Microchip-Evil-Stamp/modules/picker.lua").Toggle()',
            category = 'ui',
        },
    })
end
