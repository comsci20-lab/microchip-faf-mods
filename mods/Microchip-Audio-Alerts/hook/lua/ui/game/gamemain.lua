ForkThread(function()
    WaitSeconds(1)
    if SessionIsReplay() or IsObserver() then return end
    local army = GetFocusArmy()
    if army < 1 then return end
    local alerts = import('/mods/Microchip-Audio-Alerts/modules/alerts.lua')
    while GetFocusArmy() == army and not IsObserver() and not SessionIsGameOver() do
        if not SessionIsPaused() then alerts.Update(GetEconomyTotals()) end
        WaitSeconds(0.2)
    end
end)
