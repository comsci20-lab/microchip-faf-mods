-- Read the local economy independently of the selected ReUI layout.
ForkThread(function()
    WaitSeconds(1)
    if SessionIsReplay() or IsObserver() then return end
    local army = GetFocusArmy()
    if army < 1 then return end

    -- FAF mounts mod sound banks at startup. An install during a session may need a restart.
    local bank = 'MicrochipEconomy'
    local custom = DiskGetFileInfo('/sounds/' .. bank .. '.xsb') and DiskGetFileInfo('/sounds/' .. bank .. '.xwb')
    local alert = custom and Sound({ Bank = bank, Cue = 'LowResource' })
        or Sound({ Bank = 'Interface', Cue = 'UI_Menu_Error_01' })
    local low = {}

    local function EnteredCritical(totals, resource)
        local capacity = totals.maxStorage[resource]
        if not capacity or capacity <= 0 then return false end
        local fraction = totals.stored[resource] / capacity
        if fraction >= 0.20 then
            low[resource] = false
        elseif fraction <= 0.10 and not low[resource] then
            low[resource] = true
            return true
        end
        return false
    end

    while GetFocusArmy() == army and not IsObserver() do
        local totals = GetEconomyTotals()
        if totals and totals.stored and totals.maxStorage then
            -- Update both thresholds before playing so a simultaneous drop produces one alert.
            local massLow = EnteredCritical(totals, 'MASS')
            local energyLow = EnteredCritical(totals, 'ENERGY')
            if massLow or energyLow then PlaySound(alert) end
        end
        WaitSeconds(0.5)
    end
end)
