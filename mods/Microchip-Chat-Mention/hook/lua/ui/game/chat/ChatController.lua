local Mention = import('/mods/Microchip-Chat-Mention/modules/mentions.lua')
local oldReceive, oldAppend = OnReceive, AppendEntry
local incoming

-- Both live chat implementations submit exactly once here, after commands,
-- taunts and invalid recipients have been handled. Never use the receive echo.
local oldSessionSend = SessionSendChatMessage
local dictated = false
function SendDictated(text, attachCamera)
    dictated = true
    local ok, err = pcall(Send, text, attachCamera)
    dictated = false
    if not ok then error(err) end
end

local function ForwardToMic(msg)
    if dictated or not rawget(_G, 'MicrochipDiscordMic') or SessionIsReplay() or IsObserver() then return end
    if type(msg) ~= 'table' or not msg.Chat or msg.Observer or (msg.to ~= 'all' and msg.to ~= 'allies') then return end
    if type(msg.text) ~= 'string' or not string.find(msg.text, '%S') or string.find(msg.text, '^%s*/') then return end
    local config = Mention.Settings()
    if not config.discordMic then return end
    -- Only the local pipe gets this flag. Never modify the game message.
    local payload = config.discordMonitor and ('\001DJM\001' .. msg.text) or msg.text
    if not MicrochipDiscordMic(payload) then
        AppendLocalSystemMessage('DJ Discord Mic unavailable. Start the desktop companion to speak chat.')
    end
end

if oldSessionSend then
    function SessionSendChatMessage(first, second)
        local result
        if second then result = oldSessionSend(first, second) else result = oldSessionSend(first) end
        pcall(ForwardToMic, second or first)
        return result
    end
end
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
