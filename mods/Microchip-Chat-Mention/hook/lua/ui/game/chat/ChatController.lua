local Mention = import('/mods/Microchip-Chat-Mention/modules/mentions.lua')
local oldReceive, oldAppend = OnReceive, AppendEntry
local incoming
-- Sim delivery may use an army nickname, or arrive before the client list is available.
-- FAF stamps an ID before sending; keep only the most recent local sends.
local sentIds, sentSlot = {}, 1
local oldSendThroughSim = SendThroughSim
if oldSendThroughSim then
    function SendThroughSim(message)
        oldSendThroughSim(message)
        if message.Id then
            sentIds[sentSlot] = message.Id
            sentSlot = sentSlot == 128 and 1 or sentSlot + 1
        end
    end
end

function OnReceive(sender, message)
    local previous = incoming
    incoming = {sender = sender, message = message}
    if type(message) == 'table' and message.Id then
        for _, id in ipairs(sentIds) do
            if id == message.Id then incoming = nil; break end
        end
    end
    oldReceive(sender, message)
    incoming = previous
end

function AppendEntry(entry)
    oldAppend(entry)
    -- Only received chat has sender context. A private outgoing echo is appended directly.
    if incoming and entry and IsValidEntry(entry) then
        Mention.Receive(incoming.sender, incoming.message, entry)
    end
end
