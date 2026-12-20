local Prefs = import('/lua/user/prefs.lua')
local Allocate = import('/mods/Microchip-Eco-Sharing/modules/allocation.lua')
local settings, scores, lastSent = false, {}, {}
local initialized, listening, owner, lastTick = false, false, false, -1
local lastRoundTick, lastRoundTime = false, false
local status = 'Automatic sharing is off'

function Settings()
    if not settings then
        settings = Prefs.GetFromCurrentProfile('microchip_eco_sharing') or Allocate.Defaults()
        local defaults = Allocate.Defaults()
        for key, value in pairs(defaults) do if settings[key] == nil then settings[key]=value end end
    end
    return settings
end

function Status() return status end

function SelectionCount(value, allies)
    local count = 0
    for _, ally in ipairs(allies or Allies()) do
        local selected = value.targets[ally.name] or {}
        if selected.MASS or selected.ENERGY then count = count + 1 end
    end
    return count
end

local function Announce(focus, gift)
    local army = GetArmiesTable().armiesTable[focus]
    local ok, problem = pcall(function()
        local chat = import('/lua/ui/game/chat/ChatController.lua')
        local clients = chat.FindClients()
        local function Send(resource, amount)
            amount = math.floor(amount or 0)
            if amount <= 0 then return end
            local message = string.format('Sent %s %d to %s', resource, amount, gift.name)
            SessionSendChatMessage(clients, {from=army.nickname, to='allies', Chat=true, Identifier='Chat', text=message})
        end
        -- Announce each requested gift without waiting for the asynchronous sim receipt.
        Send('Energy', gift.EnergyAmount)
        Send('Mass', gift.MassAmount)
    end)
    if not ok then WARN('Microchip Eco Sharing chat: ' .. tostring(problem)) end
end

function Allies()
    local result, focus = {}, GetFocusArmy()
    if focus < 1 or IsObserver() then return result end
    local info = SessionGetScenarioInfo()
    local ratings = info and info.Options and info.Options.Ratings or {}
    for index, army in pairs(GetArmiesTable().armiesTable or {}) do
        if index ~= focus and not army.civilian and not army.outOfGame and IsAlly(focus,index) then
            local rating = tonumber(ratings[army.nickname])
            table.insert(result,{id=index,name=army.nickname or ('Army '..index),colour=army.color or 'ffffffff',rating=rating})
        end
    end
    table.sort(result,function(a,b) return a.id<b.id end)
    return result
end

local function Receive(data)
    if not listening then return end
    local tick, focus = GameTick(), GetFocusArmy()
    if tick < lastTick or owner ~= focus then
        scores={}; lastSent={}; lastRoundTick=false; lastRoundTime=false
    end
    lastTick=tick; owner=focus
    if SessionIsReplay() or IsObserver() or focus < 1 then return end
    -- Keep partial score updates fresh during the cooldown without allocating a wrapper per update.
    for id, row in pairs(data or {}) do
        local snapshot = scores[id] or {}
        snapshot.data, snapshot.tick = row, tick
        scores[id] = snapshot
    end
    local now = GetSystemTimeSeconds()
    -- One sharing round can include several allies, but rounds never run faster than
    -- three real seconds OR three simulation seconds, including at faster game speeds.
    if lastRoundTick and (tick - lastRoundTick < 30 or now - lastRoundTime < 3) then
        status='Waiting for the three-second sharing interval'
        return
    end
    local current = Settings()
    local allies = Allies()
    if SelectionCount(current, allies) == 0 then
        status='Choose Energy or Mass for at least one ally in ECO.'
        return
    end
    local plan = Allocate.Plan(current,GetEconomyTotals(),allies,scores,tick,lastSent)
    local sent = false
    for _, gift in ipairs(plan) do
        -- Recheck alliance and authority immediately before normal UI callbacks.
        if GetFocusArmy() ~= focus or IsObserver() then break end
        if IsAlly(focus,gift.id) then
            SimCallback({Func='GiveResourcesToPlayer',Args={From=focus,To=gift.id,Mass=gift.Mass,Energy=gift.Energy}},false)
            lastSent[gift.id]=lastSent[gift.id] or {}
            if gift.Mass>0 then lastSent[gift.id].MASS=tick end
            if gift.Energy>0 then lastSent[gift.id].ENERGY=tick end
            status='Shared surplus with '..gift.name
            Announce(focus, gift)
            sent=true
        end
    end
    if sent then
        lastRoundTick=tick; lastRoundTime=now
    else
        status='Waiting for surplus above reserves and empty selected allies'
    end
end

local function Listen(enabled)
    if enabled and not listening then
        listening = true
        AddOnSyncHashedCallback(Receive,'Score','MicrochipEcoSharing')
    elseif not enabled and listening then
        listening = false
        RemoveOnSyncHashedCallback('Score','MicrochipEcoSharing')
    end
end

function Save(value)
    settings = value
    Prefs.SetToCurrentProfile('microchip_eco_sharing', value)
    -- New recipients need fresh readings. Keep transfer cooldowns across edits and toggles.
    scores = {}
    status = value.enabled and 'Waiting for fresh allied economy data' or 'Automatic sharing is off'
    Listen(initialized and value.enabled and not SessionIsReplay())
end

function Initialize()
    if initialized then return end
    initialized = true
    Listen(Settings().enabled and not SessionIsReplay())
end

function Stop()
    Listen(false)
    initialized=false; settings=false; scores={}; lastSent={}; owner=false; lastTick=-1
    lastRoundTick=false; lastRoundTime=false
end
