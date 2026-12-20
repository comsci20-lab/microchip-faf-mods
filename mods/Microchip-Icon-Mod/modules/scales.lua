local Catalog = import('/mods/Microchip-Icon-Mod/modules/catalog.lua').Icons
local Prefs = import('/lua/user/prefs.lua')
local prefix = '/mods/Microchip-Icon-Mod/custom-strategic-icons/'
local preference = 'microchip_icon_scales'

local function HasBinding(name)
    local kind = type(rawget(_G, name))
    return kind == 'function' or kind == 'cfunction'
end

function HasIndividualScaling()
    -- FAF-RE reports the FAF game version too. Check its UI binding and the optional icon API separately.
    return HasBinding('ScfaUi_ShapeScale') and HasBinding('SetStrategicIconScales')
end

-- Classic FAF owns this setting, including startup restore and profile saving.
function GlobalPercent()
    return math.floor((tonumber(Prefs.GetOption('strat_icon_scale')) or 1) * 100 + 0.5)
end

function ApplyGlobal(percent)
    if percent ~= 100 and percent ~= 150 and percent ~= 200 then
        return false, 'Choose 100%, 150% or 200%.'
    end
    local factor = percent / 100
    local success, saved = pcall(function()
        Prefs.SetOption('strat_icon_scale', factor)
        local options = Prefs.GetFromCurrentProfile('options')
        return options and options.strat_icon_scale == factor
    end)
    if not success or not saved then return false, 'Could not save the FAF icon size. Try Apply again.' end
    return true, 'Saved in FAF settings. All strategic icons use ' .. percent .. '%.'
end

function Validate(draft)
    local result = {}
    for _, icon in ipairs(Catalog) do
        local value = draft[icon.key]
        if value == nil then value = 100 end
        local n = tonumber(value)
        if not n or n ~= n or n < 25 or n > 400 or n ~= math.floor(n) then
            return nil, icon.name .. ': enter a whole percentage from 25 to 400.'
        end
        result[icon.key] = n
    end
    return result
end

function Load()
    local saved = Prefs.GetFromCurrentProfile(preference)
    if type(saved) ~= 'table' then saved = {} end
    local clean = {}
    for _, icon in ipairs(Catalog) do
        local value = tonumber(saved[icon.key])
        clean[icon.key] = value and value >= 25 and value <= 400 and value == math.floor(value) and value or 100
    end
    return clean
end

function Apply(draft, save)
    local clean, problem = Validate(draft)
    if not clean then return false, problem end
    if not HasIndividualScaling() then
        return false, 'Individual icon sizes require a FAF-RE build with per-icon scaling.'
    end
    local payload = {}
    for _, icon in ipairs(Catalog) do
        if clean[icon.key] ~= 100 then payload[prefix .. icon.key] = clean[icon.key] end
    end
    local ok, applied = pcall(SetStrategicIconScales, payload)
    if not ok or not applied then return false, 'Could not apply icon sizes. Settings have not been saved.' end
    if not save then return true end

    -- SetToCurrentProfile only updates the in-memory profile. Flush on Apply,
    -- including explicit resets, rather than waiting for a clean game exit.
    local success, saved = pcall(function()
        Prefs.SetToCurrentProfile(preference, clean)
        local stored = Prefs.GetFromCurrentProfile(preference)
        if type(stored) ~= 'table' then return end
        for key, value in pairs(clean) do
            if stored[key] ~= value then return end
        end
        SavePreferences()
        return true
    end)
    if not success or not saved then return false, 'Applied live, but could not save. Try Apply again.' end
    return true, 'Applied live. Sizes saved for future games.'
end
