local previousCommandIssued = OnCommandIssued
local pending = 0
local reportThread

function OnCommandIssued(command)
    if command.CommandType and command.CommandType ~= 'None' and not SessionIsReplay() and GetFocusArmy() > 0 then
        pending = pending + 1
        if not reportThread then
            reportThread = ForkThread(function()
                WaitSeconds(1)
                local count = pending
                pending = 0
                reportThread = nil
                SimCallback({ Func = 'MicrochipReportAPM', Args = { Count = count } }, false)
            end)
        end
    end
    return previousCommandIssued(command)
end
