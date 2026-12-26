local UI = import('/lua/ui/uiutil.lua')
local L = import('/lua/maui/layouthelpers.lua')
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local Wrap = import('/lua/maui/text.lua').WrapText
local Requests = import('/mods/Microchip-Chat-Mention/modules/requests.lua')
local current, queue, skipped = nil, {}, 0
local queueLimit = 5
local openingTime, closingTime = 0.36, 0.22

local function Clamp(value) return math.max(0, math.min(1, value)) end

local function OpenEase(value)
    -- A small, soft overshoot settles the card into place without a hard stop.
    local t = Clamp(value) - 1
    return 1 + 2.1 * t * t * t + 1.1 * t * t
end

local function Box(parent, x, y, width, height, color)
    local control = Bitmap(parent)
    control:SetSolidColor(color)
    control.Width:Set(L.ScaleNumber(width)); control.Height:Set(L.ScaleNumber(height))
    L.AtLeftTopIn(control, parent, x, y)
    return control
end

local function Text(parent, value, size, x, y, color)
    local control = UI.CreateText(parent, value, size, UI.bodyFont)
    control:SetColor(color or 'fff1f6ff')
    L.AtLeftTopIn(control, parent, x, y)
    control:DisableHitTest()
    return control
end

function Clear()
    queue, skipped = {}, 0
    if current and not IsDestroyed(current) then current:Destroy() end
    current = nil
end

local function GiftRow(panel, row, y, width, active)
    local message, resource = row.message, row.resource
    local bar = Group(panel)
    bar.Width:Set(L.ScaleNumber(width)); bar.Height:Set(L.ScaleNumber(24))
    L.AtLeftTopIn(bar, panel, 23, y)
    local tint = resource == 'Energy' and 'ffffdc70' or 'ff88e785'
    local step = math.min(68, math.floor(width / 7))
    local title = resource .. ' > ' .. message.sender
    local caption = Text(bar, title, 13, 0, 3, tint)
    if caption:GetStringAdvance(title) > L.ScaleNumber(width - step * 4 - 5) then
        caption:SetText(resource .. ' > #' .. message.target)
    end
    local buttons = {}
    local function Finish(status)
        for _, button in ipairs(buttons) do button:Hide() end
        Text(bar, status, 12, width - step * 4, 4, tint)
    end
    if row.status then Finish(row.status); return bar end
    for i, value in ipairs({25, 50, 75, 100}) do
        local percent = value
        local button = Box(bar, width - (5 - i) * step, 0, step - 4, 23, 'ff253e50')
        buttons[i] = button
        local label = Text(button, percent .. '%', 13, 0, 0, tint)
        L.AtCenterIn(label, button)
        button.HandleEvent = function(self, event)
            if event.Type == 'MouseEnter' then self:SetSolidColor('ff416780')
            elseif event.Type == 'MouseExit' then self:SetSolidColor('ff253e50')
            elseif event.Type == 'ButtonPress' and event.Modifiers.Left and not row.status and active() then
                row.status = Requests.Give(message, resource, percent) and (percent .. '% requested') or 'Unavailable'
                Finish(row.status)
                return true
            end
            return false
        end
    end
    return bar
end

local ShowNext
ShowNext = function()
    if current or not queue[1] then return end
    local messages = table.remove(queue, 1)
    local first = messages[1]
    local single = not messages[2]
    local fontSize = first.fontSize or 17
    local lineHeight = fontSize + 7
    local frame = GetFrame(0)
    local width = math.min(640, frame.Width() / L.ScaleNumber(1) - 40)
    local panel = Group(frame)
    current = panel
    panel.Width:Set(L.ScaleNumber(width))
    panel.Depth:Set(frame:GetTopmostDepth() + 20)
    L.AtHorizontalCenterIn(panel, frame)

    local measure = Text(panel, '', fontSize, 24, 66)
    local rows = {}
    local hasMention, playSound = false, false
    local function Measure(text) return measure:GetStringAdvance(text) end
    for _, message in ipairs(messages) do
        hasMention = hasMention or message.matched
        playSound = playSound or message.sound
        local content = single and message.text or (message.sender .. ': ' .. message.text)
        local wrapped = Wrap(content, L.ScaleNumber(width - 48), Measure)
        for index, line in ipairs(wrapped) do
            table.insert(rows, {
                text = line, color = not single and message.matched and 'ffff8984' or 'fff1f6ff',
                onDisplay = index == 1 and message.onDisplay or nil,
            })
        end
        if message.reply then
            lineHeight = math.max(lineHeight, 27)
            table.insert(rows, {reply=message.reply})
        end
        if message.requests and Requests.Eligible(message.target, message.sender) then
            lineHeight = math.max(lineHeight, 27)
            for _, resource in ipairs({'Mass', 'Energy'}) do
                if message.requests[resource] then
                    table.insert(rows, {message=message, resource=resource})
                end
            end
        end
    end
    measure:Destroy()
    -- Keep the footer and navigation inside the frame, even with large fonts.
    local available = frame.Height() / L.ScaleNumber(1) - 78 - 78 - 16
    local visible = math.min(table.getn(rows), math.max(1, math.floor(available / lineHeight)))
    local height = 78 + visible * lineHeight
    panel.Height:Set(L.ScaleNumber(height))
    local accent = hasMention and 'ffff8984' or 'ff59e0cf'
    local background = Box(panel, 0, 0, width, height, hasMention and 'f22e171c' or 'f20c1520')
    background.Depth:Set(panel.Depth() - 1); background:DisableHitTest()
    Box(panel, 0, 0, 4, height, accent):DisableHitTest()
    local heading = single and first.sender or (tostring(table.getn(messages)) .. ' chat messages')
    if skipped > 0 then
        heading = heading .. '  (+' .. skipped .. ' in chat)'
        skipped = 0
    end
    Text(panel, heading, 12, 23, 12, accent)
    local born, closing = GetSystemTimeSeconds(), nil
    local expires = born + openingTime + first.seconds
    local function Active()
        local now = GetSystemTimeSeconds()
        return not closing and now >= born + openingTime and now < expires
    end
    local labels = {}
    local function Render(page)
        for i = 1, visible do
            if labels[i] then labels[i]:Destroy(); labels[i] = nil end
            local row = rows[(page - 1) * visible + i]
            local y = 41 + (i - 1) * lineHeight
            if row and row.reply then
                local button = Box(panel, 23, y, width - 46, 24, 'ff16394b')
                Text(button, 'Voice reply  /  ' .. row.reply.name, 13, 8, 3, 'ff59e0cf')
                button.HandleEvent = function(self, event)
                    if event.Type ~= 'ButtonPress' or not Active() then return false end
                    import('/mods/Microchip-Chat-Mention/modules/voice.lua').Reply(row.reply)
                    return true
                end
                labels[i] = button
            elseif row and row.resource then
                labels[i] = GiftRow(panel, row, y, width - 46, Active)
            elseif row then
                labels[i] = Text(panel, row.text, fontSize, 23, y, row.color)
                if row.onDisplay then
                    local ok, problem = pcall(row.onDisplay)
                    row.onDisplay = nil
                    if not ok then WARN('Microchip chat toaster speech: ' .. tostring(problem)) end
                end
            end
        end
    end
    Render(1)
    local countdown = Text(panel, '', 11, width - 96, height - 26, 'ff9fb1c2')
    local track = Box(panel, 4, height - 3, width - 4, 3, 'ff263645'); track:DisableHitTest()
    local progress = Box(panel, 4, height - 3, width - 4, 3, accent); progress:DisableHitTest()
    local close = Box(panel, width - 37, 9, 28, 28, 'ff1d2b3b')
    local cross = Text(close, 'X', 15, 0, 0, 'ffc4d2e0'); L.AtCenterIn(cross, close)
    if visible < table.getn(rows) then
        local page, pages = 1, math.ceil(table.getn(rows) / visible)
        local nextPage = Box(panel, 22, height - 31, 100, 24, 'ff1d2b3b')
        local indicator = Text(nextPage, '1 / ' .. pages .. '  >', 12, 0, 0, accent)
        L.AtCenterIn(indicator, nextPage)
        nextPage.HandleEvent = function(self, event)
            if event.Type ~= 'ButtonPress' or closing then return false end
            page = page == pages and 1 or page + 1
            indicator:SetText(page .. ' / ' .. pages .. '  >')
            Render(page)
            expires = GetSystemTimeSeconds() + first.seconds
            return true
        end
    end
    local offset, alpha, closeOffset, closeAlpha = -28, 0, -28, 0
    local function Close(now)
        if closing then return end
        closing, closeOffset, closeAlpha = now, offset, alpha
    end
    close.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' then Close(GetSystemTimeSeconds()); return true end
        if event.Type == 'MouseEnter' then self:SetSolidColor('ff3b566d')
        elseif event.Type == 'MouseExit' then self:SetSolidColor('ff1d2b3b') end
        return false
    end
    local lastSecond, lastWidth, settled
    panel:SetNeedsFrameUpdate(true)
    panel.OnFrame = function(self, delta)
        local now = GetSystemTimeSeconds()
        local remaining = math.max(0, math.min(first.seconds, expires - now))
        local seconds = math.ceil(remaining)
        if seconds ~= lastSecond then
            lastSecond = seconds
            countdown:SetText(tostring(seconds) .. 's left')
        end
        local pixels = math.floor(L.ScaleNumber((width - 4) * remaining / first.seconds) + 0.5)
        if pixels ~= lastWidth then
            lastWidth = pixels
            progress.Width:Set(pixels)
        end
        if remaining == 0 then Close(now) end
        -- Once open, only the countdown and progress bar change.
        if settled and not closing then return end
        if closing then
            local t = Clamp((now - closing) / closingTime)
            local ease = t * t * (3 - 2 * t)
            offset, alpha = closeOffset - 22 * ease, closeAlpha * (1 - ease)
        else
            local t = Clamp((now - born) / openingTime)
            settled = t == 1
            offset = -28 * (1 - OpenEase(t))
            -- This engine's Lua uses ^ for XOR; spell out the cubic product.
            local inverse = 1 - t
            alpha = 1 - inverse * inverse * inverse
        end
        self.Top:Set(math.max(0, frame.Top()) + L.ScaleNumber(78 + offset))
        self:SetAlpha(alpha, true)
        if closing and now - closing >= closingTime then
            self:SetNeedsFrameUpdate(false)
            self:Destroy(); current = nil; ShowNext()
        end
    end
    -- Keep the animated control on-screen from its first frame. Slide a short
    -- distance down from the HUD instead of starting outside the viewport.
    panel.Top:Set(math.max(0, frame.Top()) + L.ScaleNumber(50))
    panel:SetAlpha(0, true)
    if playSound then
        -- An unavailable audio cue must not remove an otherwise valid popup.
        local ok, problem = pcall(function() PlaySound(Sound({Bank = 'Interface', Cue = 'UI_Comm_UEF_In'})) end)
        if not ok then WARN('Microchip chat toaster sound: ' .. tostring(problem)) end
    end
end

function Preview(message)
    -- Tests must show the current draft now, not wait behind earlier previews.
    Clear()
    Push(message)
end

function Push(message)
    PushBatch({message})
end

local function Important(messages)
    for _, message in ipairs(messages) do
        if message.matched or message.requests then return true end
    end
    return false
end

function PushBatch(messages, omitted)
    if not messages[1] then return end
    if current and IsDestroyed(current) then current = nil end
    skipped = skipped + (omitted or 0)
    -- Never interrupt the visible page or speak discarded messages. Keep the
    -- remaining batches in order, including when Show All is enabled.
    if table.getn(queue) >= queueLimit then
        local drop
        for i, pending in ipairs(queue) do
            if not Important(pending) then drop = i; break end
        end
        if not drop and not Important(messages) then
            skipped = skipped + table.getn(messages)
            return
        end
        skipped = skipped + table.getn(table.remove(queue, drop or 1))
    end
    table.insert(queue, messages)
    local ok, problem = pcall(ShowNext)
    if not ok then Clear(); WARN('Microchip chat toaster popup: ' .. tostring(problem)) end
end

-- Keep dictation independent of the timed notification queue.
local voicePanel, meter
function VoiceLevel(percent)
    if meter and not IsDestroyed(meter) then
        meter.Width:Set(L.ScaleNumber(math.max(1, math.min(100, percent))))
    end
end

function VoicePanel(title, body, action, accept, cancel)
    if voicePanel and not IsDestroyed(voicePanel) then voicePanel:Destroy() end
    voicePanel, meter = nil, nil
    if not title then return end
    local frame = GetFrame(0)
    local width = math.min(620, frame.Width() / L.ScaleNumber(1) - 40)
    local panel = Group(frame)
    voicePanel = panel
    panel.Width:Set(L.ScaleNumber(width))
    panel.Depth:Set(frame:GetTopmostDepth() + 30)
    L.AtHorizontalCenterIn(panel, frame)
    L.AtVerticalCenterIn(panel, frame)
    local background = Box(panel, 0, 0, width, 1, 'fa0c1520')
    background:DisableHitTest()
    local y = 12
    local function Paragraph(value, color)
        if value == '' then return end
        local measure = Text(panel, '', 16, 18, y)
        local lines = Wrap(value, L.ScaleNumber(width - 36), function(t) return measure:GetStringAdvance(t) end)
        measure:Destroy()
        for _, line in ipairs(lines) do
            Text(panel, line, 16, 18, y, color)
            y = y + 23
        end
    end
    Paragraph(title, 'ff59e0cf')
    Paragraph(body, 'fff1f6ff')
    local function Button(x, label, fn)
        local button = Box(panel, x, y + 8, 112, 30, 'ff1c4256')
        L.AtCenterIn(Text(button, label, 15, 0, 0), button)
        button.HandleEvent = function(self, event)
            if event.Type ~= 'ButtonPress' then return false end
            fn()
            return true
        end
    end
    if action == 'Finish' and width > 380 then
        local start = math.floor((width - 100) / 2)
        Box(panel, start, y + 20, 100, 6, 'ff263645'):DisableHitTest()
        meter = Box(panel, start, y + 20, 1, 6, 'ff59e0cf')
        meter:DisableHitTest()
    end
    if accept then Button(width - 130, action, accept) end
    if cancel then Button(18, 'Cancel', cancel); y = y + 40 end
    panel.Height:Set(L.ScaleNumber(y + 12))
    background.Height:Set(L.ScaleNumber(y + 12))
end
