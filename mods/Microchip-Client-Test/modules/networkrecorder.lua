-- Pure formatting/state for a passive, local-only multiplayer recorder.
local function Valid(value)
    return type(value) == 'number' and value == value and math.abs(value) < 1000000000000
end
local function Number(value)
    if Valid(value) then
        return string.format('%.3f', value)
    end
    return '-'
end
local function Text(value)
    return string.sub(string.gsub(tostring(value or '-'), '[%c"|]', '_'), 1, 80)
end
-- One pass over the peers, without names, sorted lists or per-sender command buffers.
local function Summary(clients)
    local peers, connected, ping, quiet, wait = 0, 0
    for id, client in pairs(clients) do
        if type(id) == 'number' and type(client) == 'table' and not client['local'] then
            peers = peers + 1
            if client.connected then
                connected = connected + 1
                if Valid(client.ping) and client.ping >= 0 and (not ping or client.ping > ping) then ping = client.ping end
                if Valid(client.quiet) and client.quiet >= 0 and (not quiet or client.quiet > quiet) then quiet = client.quiet end
                local net = client.fafReNetwork
                local pct = type(net) == 'table' and net.waitPercent
                if Valid(pct) and pct >= 0 and (not wait or pct > wait) then wait = pct end
            end
        end
    end
    return ' remote_peers=' .. peers .. ' connected=' .. connected .. ' max_ping_ms=' .. Number(ping) ..
        ' max_quiet_ms=' .. Number(quiet) .. ' max_wait_pct=' .. Number(wait)
end
function New(light)
    local recorder = {}
    function recorder:Capture(clients, now, tick)
        local elapsed = self.time and now - self.time or nil
        local tps = elapsed and elapsed > 0 and type(tick) == 'number' and type(self.tick) == 'number'
            and tick >= self.tick and (tick - self.tick) / elapsed or nil
        local sample = 'MicrochipNetDiag SAMPLE wall=' .. Number(now) .. ' elapsed=' .. Number(elapsed) ..
            ' tick=' .. Number(tick) .. ' ticks_per_second=' .. Number(tps)
        self.time, self.tick = now, tick
        if light then return {sample .. Summary(clients)} end
        local lines = {sample}
        local ids = {}
        for id in pairs(clients) do
            if type(id) == 'number' then table.insert(ids, id) end
        end
        table.sort(ids)
        for position, id in ipairs(ids) do
            if position > 32 then break end
            local client = clients[id]
            local data = type(client.fafReNetwork) == 'table' and client.fafReNetwork or {}
            local buffers = {}
            for _, sender in ipairs(ids) do
                if table.getn(buffers) >= 32 then break end
                if type(data.buffers) == 'table' and type(data.buffers[sender]) == 'number' then
                    table.insert(buffers, tostring(sender) .. ':' .. Number(data.buffers[sender]))
                end
            end
            table.insert(lines, 'MicrochipNetDiag PEER id=' .. tostring(id) .. ' engine_index=' .. tostring(id - 1) .. ' name="' .. Text(client.name) ..
                '" local=' .. tostring(client['local'] == true) .. ' connected=' .. tostring(client.connected == true) ..
                ' maxsp=' .. Number(client.maxSP) .. ' ping_ms=' .. Number(client.ping) .. ' quiet_ms=' .. Number(client.quiet) ..
                ' dispatched=' .. Number(data.dispatched) .. ' available=' .. Number(data.available) ..
                ' wait_pct=' .. Number(data.waitPercent) .. ' longest_wait_ms=' .. Number(data.longestWaitMs) ..
                ' observed_seconds=' .. Number(data.waitObservedSeconds) .. ' actual_rate=' .. Number(data.actualRate) .. ' requested_rate=' .. Number(data.requestedRate) ..
                ' bottleneck="' .. Text(data.bottleneck) .. '" buffers=[' .. table.concat(buffers, ',') .. ']')
        end
        return lines
    end
    return recorder
end
return {New = New}
