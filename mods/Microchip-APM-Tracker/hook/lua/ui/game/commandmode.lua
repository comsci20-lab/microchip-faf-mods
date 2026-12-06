local previousCommandIssued = OnCommandIssued
local tracker = import('/mods/Microchip-APM-Tracker/tracker.lua')

function OnCommandIssued(command)
    if command.CommandType and command.CommandType ~= 'None' and not SessionIsReplay() and GetFocusArmy() > 0 then
        tracker.Count()
    end
    return previousCommandIssued(command)
end
