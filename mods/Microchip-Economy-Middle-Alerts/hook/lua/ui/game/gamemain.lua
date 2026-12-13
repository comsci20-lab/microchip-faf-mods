-- Read the local economy independently of the selected ReUI layout.
ForkThread(function()
    WaitSeconds(1)
    if SessionIsReplay() or IsObserver() then return end
    local army = GetFocusArmy()
    if army < 1 then return end

    local mass = Sound({ Bank = 'Interface', Cue = 'UI_Comm_UEF_In' })
    local energy = Sound({ Bank = 'Interface', Cue = 'UI_Menu_Error_01' })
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
            -- Give energy priority and leave a gap before a simultaneous mass alert.
            if EnteredCritical(totals, 'ENERGY') then
                PlaySound(energy)
                WaitSeconds(0.4)
                PlaySound(energy)
                WaitSeconds(0.6)
            elseif EnteredCritical(totals, 'MASS') then
                PlaySound(mass)
            end
        end
        WaitSeconds(0.5)
    end
end)
