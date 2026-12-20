-- Read the battle simulation's recon data. Only the local UI receives these snapshots.
local function PublishSightings()
    while true do
        local focus = GetFocusArmy()
        if focus > 0 then
            local visible = {}
            for _, brain in pairs(ArmyBrains) do
                if IsEnemy(focus, brain:GetArmyIndex()) then
                    for _, unit in ipairs(brain:GetListOfUnits(categories.SELECTABLE, false, false)) do
                        local blip = unit:GetBlip(focus)
                        if not unit.Dead and blip and blip:IsSeenNow(focus) then
                            -- Missing flags are false. Do not send four false fields for ordinary units.
                            table.insert(visible, {
                                id = unit:GetEntityId(), blueprint = unit.UnitId,
                                position = unit:GetPosition(), building = unit:GetFractionComplete() < 1 or nil,
                                structure = EntityCategoryContains(categories.STRUCTURE, unit) or nil,
                                bomber = EntityCategoryContains(categories.BOMBER, unit) or nil,
                                strategic = EntityCategoryContains(categories.STRATEGICBOMBER, unit) or nil,
                            })
                        end
                    end
                end
            end
            Sync.MicrochipEnemyUnitAlert = {army = focus, units = visible}
        end
        WaitTicks(5)
    end
end

local PreviousBeginSession = BeginSession
function BeginSession()
    PreviousBeginSession()
    ForkThread(PublishSightings)
end
