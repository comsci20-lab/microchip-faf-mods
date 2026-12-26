-- Interpret only the local transcript. Received chat is never a command.
local function Clean(text)
    return (string.gsub(string.lower(text), '[%s%p]+$', ''))
end

local function After(text, prefix)
    local _, last = string.find(string.lower(text), '^' .. prefix .. '[%s,:%.!%-]+')
    if last then return string.sub(text, last + 1) end
end

local function Vocabulary(text)
    local replacements = {
        {'[Tt]ee [Tt]hree', 'T3'}, {'[Tt]ech [Tt]hree', 'T3'},
        {'[Tt]ech [Tt]wo', 'T2'}, {'[Tt]ech [Oo]ne', 'T1'},
        {'[Aa]nti[ %-][Aa]ir', 'AA'}, {'[Mm]onkey [Ll]ord', 'Monkeylord'},
        {'[Aa] [Cc] [Uu]', 'ACU'}, {'[Ss] [Mm] [Dd]', 'SMD'}, {'[Aa] [Ss] [Ff]s', 'ASFs'},
        {'[Oo]ne [Tt]housand [Mm]ass', '1k mass'},
    }
    for _, item in ipairs(replacements) do
        text = string.gsub(' ' .. text .. ' ', '(%W)' .. item[1] .. '(%W)', '%1' .. item[2] .. '%2')
        text = string.sub(text, 2, -2)
    end
    return text
end

local function Private(text, config)
    local selected, body
    for id, army in pairs(GetArmiesTable().armiesTable) do
        if id ~= GetFocusArmy() and army.nickname and not army.civilian and not army.outOfGame and army.human ~= false then
            local name = string.lower(army.nickname)
            local alias = config.pronunciations[name]
            for _, candidate in ipairs({name, alias and alias.say and string.lower(alias.say)}) do
                local rest = After(text, string.gsub(candidate, '(%W)', '%%%1'))
                if rest and rest ~= '' then
                    if selected and (selected.id ~= id or body ~= rest) then return nil end
                    selected, body = {id=id, name=army.nickname}, rest
                end
            end
        end
    end
    return selected, body
end

local actions = {
    ['read last message']='last', ['read last three messages']='three', ['read last 3 messages']='three',
    ['repeat']='repeat', ['cancel']='cancel', ['send']='send', ['mute chat']='mute', ['unmute chat']='unmute',
}

function Parse(text, config, reply, fromPopup)
    local action = actions[Clean(text)]
    if action then return {action=action} end
    local command = Clean(text)
    if command == 'message' or command == 'whisper' or command == 'reply' or command == 'team'
        or command == 'all chat' then return nil, 'No message to send' end
    local target, body, explicit
    local response = After(text, 'reply')
    if fromPopup or response then
        if not reply then return nil, 'No recent message to reply to' end
        target, body = reply, response or text
    elseif After(text, 'message') or After(text, 'whisper') then
        target, body = Private(After(text, 'message') or After(text, 'whisper'), config)
        if not target then return nil, 'No unique player found. Check Names and try again.' end
    elseif After(text, 'all chat') then
        target, body = {id='all'}, After(text, 'all chat')
    else
        body = After(text, 'team') or After(text, 'allies')
        explicit = body ~= nil
        target, body = {id=explicit and 'allies' or config.defaultChat}, body or text
    end
    if not target.id or not body or not string.find(body, '%S') or string.find(body, '^%s*/')
        or string.find(body, '%c') or string.len(body) > 220 then
        return nil, 'Invalid message or unavailable recipient'
    end
    return {id=target.id, name=target.name, text=config.fafWords and Vocabulary(body) or body,
        explicit=explicit or fromPopup or response ~= nil}
end
