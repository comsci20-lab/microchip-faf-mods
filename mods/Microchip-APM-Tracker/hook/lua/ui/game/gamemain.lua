local tracker = import('/mods/Microchip-APM-Tracker/tracker.lua')
local previousCreateUI = CreateUI

function CreateUI(isReplay)
    previousCreateUI(isReplay)
    if not isReplay and not SessionIsReplay() then
        RegisterChatFunc(tracker.Receive, tracker.Identifier)
        RemoveBeatFunction(nil, tracker.Identifier)
        AddBeatFunction(tracker.Update, true, tracker.Identifier)
    end
end
