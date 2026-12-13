-- Match short calls and requests without treating gift receipts or offers as requests.
local aliases = {
    energy='Energy', power='Energy', pwr='Energy', enrg='Energy', engy='Energy',
    energi='Energy', enery='Energy', energry='Energy', elec='Energy', mass='Mass',
}
local prompts = {
    need=true, needing=true, want=true, give=true, gimme=true, giv=true, send=true,
    share=true, donate=true, spare=true, boost=true, dump=true, feed=true, help=true,
    pls=true, plz=true, please=true, plss=true, plzz=true, neede=true, stall=true,
    stalling=true, stalled=true, low=true, urgent=true, asap=true,
}

function Detect(text)
    local words = string.gsub(string.lower(text), "'", "")
    local s = ' ' .. string.gsub(words, "[^%w]+", " ") .. ' '
    for _, phrase in ipairs({' sent ', ' received ', ' thanks ', ' thank ', ' who need',
        ' anyone need', ' anybody need', ' you need', ' u need', ' need any ', ' needs ', ' dont need ', ' don t need ',
        ' no need ', ' not need ', ' stop ', ' i ll send ', ' ill send ', ' i give ',
        ' i can send ', ' i can give ', ' ill give ', ' need to send ', ' send you ', ' give you ', ' mass torp', ' mass fab', ' mass extractor',
        ' mass storage', ' energy storage', ' fire power', ' power plant', ' power gen', ' build more power ', ' build power ', ' make power '}) do
        if string.find(s, phrase, 1, true) then return end
    end
    if string.find(s, '^ +need [a-z]+ +$') and string.find(text, '?') then
        -- A question like "need energy?" is usually an offer.
        return
    end
    local result, requested, bare, found = {}, false, true, false
    for word in string.gfind(s, '%w+') do
        local resource = aliases[word]
        if string.find(word, '^e+$') or string.find(word, '^energy+$') then resource = 'Energy'
        elseif string.find(word, '^m+$') or string.find(word, '^mass+$') then resource = 'Mass' end
        if resource then
            result[resource], found = true, true
        elseif word ~= 'and' and word ~= 'or' and word ~= 'now' and word ~= 'some' then
            bare = false
        end
        if prompts[word] or string.find(word, '^pl[sz]+$') then requested = true end
    end
    if found and (bare or requested or string.find(s, ' can i have ') or string.find(s, ' can i get ')
        or string.find(s, ' out of ') or string.find(s, '^ +more ') or string.find(s, ' could i have ')) then return result end
end

function Eligible(target, sender)
    local focus = GetFocusArmy()
    if type(target) ~= 'number' or target < 1 or focus < 1 or target == focus or SessionIsReplay()
        or IsObserver() or SessionIsGameOver() then return false end
    local armies = GetArmiesTable().armiesTable
    local ally = armies[target]
    return armies[focus] and not armies[focus].outOfGame and ally and ally.nickname == sender
        and not ally.outOfGame and not ally.civilian and IsAlly(focus, target)
end

function Give(message, resource, percent)
    if percent ~= 25 and percent ~= 50 and percent ~= 75 and percent ~= 100 then return false end
    if not message.requests or not message.requests[resource] or
        not Eligible(message.target, message.sender) then return false end
    message.requests[resource] = false
    SimCallback({Func='GiveResourcesToPlayer', Args={
        From=GetFocusArmy(), To=message.target,
        Mass=resource == 'Mass' and percent / 100 or 0,
        Energy=resource == 'Energy' and percent / 100 or 0,
    }}, false)
    return true
end
