local function ScoutReports()
    local scouts = categories.AIR * categories.SCOUT
    local bombers = categories.STRATEGICBOMBER * categories.TECH3
    local reported = {}
    while true do
        for _, brain in pairs(ArmyBrains) do
            if brain.BrainType == 'Human' and not brain:IsDefeated() then
                local army = brain:GetArmyIndex()
                reported[army] = reported[army] or {}
                for _, scout in ipairs(brain:GetListOfUnits(scouts, false, true)) do
                    if not scout.Dead and scout:IsIntelEnabled('Vision') then
                        local nearby = brain:GetUnitsAroundPoint(bombers, scout:GetPosition(), scout:GetIntelRadius('Vision'), 'Enemy')
                        for _, unit in ipairs(nearby) do
                            local blip = unit:GetBlip(army)
                            if not unit.Dead and blip and blip:IsSeenNow(army) then
                                local id = unit:GetEntityId()
                                local stage = unit:GetFractionComplete() < 1 and 'building' or 'complete'
                                if reported[army][id] ~= stage then
                                    reported[army][id] = stage
                                    -- Local focus controls UI output only.
                                    if GetFocusArmy() == army then
                                        Sync.MicrochipScoutBombers = Sync.MicrochipScoutBombers or {}
                                        table.insert(Sync.MicrochipScoutBombers, {
                                            army = army, stage = stage, position = unit:GetPosition(),
                                        })
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
        WaitTicks(5)
    end
end

local PreviousBeginSession = BeginSession
function BeginSession()
    PreviousBeginSession()
    ForkThread(ScoutReports)
end
