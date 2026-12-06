local PreviousOnSync = OnSync
function OnSync()
    local sightings = Sync.MicrochipEnemyUnitAlert
    PreviousOnSync()
    if sightings and not SessionIsReplay() and not IsObserver() then
        import('/lua/ui/game/gamemain.lua').MicrochipReceiveSightings(sightings)
    end
end
