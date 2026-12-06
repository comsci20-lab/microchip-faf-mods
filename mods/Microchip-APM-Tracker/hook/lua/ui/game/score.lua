local UIUtil = import('/lua/ui/uiutil.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local apmValues = {}
local labels = {}
local previousCreateScoreUI = CreateScoreUI

function SetMicrochipAPM(values)
    apmValues = values
    for army, label in pairs(labels) do
        if not IsDestroyed(label) then
            label:SetText(tostring(values[army] or '--') .. ' APM')
        end
    end
end

function CreateScoreUI(parent)
    previousCreateScoreUI(parent)
    labels = {}
    local armies = GetArmiesTable().armiesTable
    for _, row in ipairs(controls.armyLines) do
        local army = row.armyID
        if army and armies[army] and armies[army].human then
            local label = UIUtil.CreateText(row, '', 12, UIUtil.bodyFont)
            LayoutHelpers.LeftOf(label, row.faction, 10)
            LayoutHelpers.AtVerticalCenterIn(label, row)
            label:SetDropShadow(true)
            label:DisableHitTest()
            labels[army] = label
        end
    end
    SetMicrochipAPM(apmValues)
end
