Identifier = 'MicrochipAPMTrackerV2'
local buckets, reports = {}, {}
local lastUpdate, lastSent = -1, -10

function Count()
    local second = math.floor(GameTick() / 10)
    buckets[second] = (buckets[second] or 0) + 1
end

function Receive(sender, data)
    local value = data.APM
    if type(sender) ~= 'string' or type(value) ~= 'number' or value < 0
        or value > 1000000 or value ~= math.floor(value) then return end
    reports[sender] = { value = value, second = math.floor(GameTick() / 10) }
end

function Update()
    local second = math.floor(GameTick() / 10)
    if second == lastUpdate then return end
    lastUpdate = second
    local total = 0
    for time, count in pairs(buckets) do
        if time <= second - 60 then buckets[time] = nil else total = total + count end
    end
    local values = {}
    local localName
    for _, client in pairs(GetSessionClients() or {}) do
        if client['local'] then localName = client.name; break end
    end
    local participating = false
    for army, player in pairs(GetArmiesTable().armiesTable) do
        if player.human then
            if player.nickname == localName or (not SessionIsMultiplayer() and army == GetFocusArmy()) then
                values[army] = total
                participating = true
            else
                local report = reports[player.nickname]
                if report and second - report.second <= 15 then values[army] = report.value end
            end
        end
    end
    import('/lua/ui/game/score.lua').SetMicrochipAPM(values)
    if participating and SessionIsMultiplayer() and second - lastSent >= 5 then
        lastSent = second
        SessionSendChatMessage({ Identifier = Identifier, APM = total })
    end
end
