local previousCallback = DoCallback
local sourceArmy = import('/lua/simutils.lua').GetCurrentCommandSourceArmy
local history = {}
local publisher

local function Publish()
    while true do
        WaitTicks(10)
        local cutoff = math.floor(GetGameTick() / 10) - 60
        local values = {}
        for army, buckets in pairs(history) do
            local total = 0
            for second, count in pairs(buckets) do
                if second <= cutoff then
                    buckets[second] = nil
                else
                    total = total + count
                end
            end
            values[army] = total
            if total == 0 then history[army] = nil end
        end
        Sync.MicrochipAPM = values
        if not next(history) then
            publisher = nil
            return
        end
    end
end

function DoCallback(name, data, units)
    if name ~= 'MicrochipReportAPM' then return previousCallback(name, data, units) end
    local army = sourceArmy()
    local count = type(data) == 'table' and data.Count
    if not army or army < 1 or type(count) ~= 'number' or count < 1
        or count > 10000 or count ~= math.floor(count) then return end
    local buckets = history[army] or {}
    history[army] = buckets
    local second = math.floor(GetGameTick() / 10)
    buckets[second] = (buckets[second] or 0) + count
    if not publisher then publisher = ForkThread(Publish) end
end
