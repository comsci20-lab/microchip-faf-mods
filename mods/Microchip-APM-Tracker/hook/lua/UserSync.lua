AddOnSyncHashedCallback(function(values)
    import('/lua/ui/game/score.lua').SetMicrochipAPM(values)
end, 'MicrochipAPM', 'MicrochipAPMTracker')
