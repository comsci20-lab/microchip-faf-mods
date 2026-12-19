local UI = import('/lua/ui/uiutil.lua')
local L = import('/lua/maui/layouthelpers.lua')
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local Edit = import('/lua/maui/edit.lua').Edit
local Popup = import('/lua/ui/controls/popups/popup.lua').Popup
local Catalog = import('/mods/Microchip-Icon-Mod/modules/catalog.lua').Icons
local Scales = import('/mods/Microchip-Icon-Mod/modules/scales.lua')
local window
local visibleRows = 6

local function Matches(text, terms)
    text = ' ' .. string.lower(text) .. ' '
    for _, term in ipairs(terms) do
        if string.len(term) <= 2 then
            if not string.find(text, ' ' .. term .. ' ', 1, true) then return false end
        elseif not string.find(text, term, 1, true) then
            return false
        end
    end
    return true
end

-- Keep all words on the same unit. A shared icon must not make "UEF Salem" match.
local function Result(icon, terms)
    local common = icon.name .. ' ' .. (icon.category or '') .. ' ' .. icon.key
    local labels, other = {}, {}
    for _, unit in ipairs(icon.units or {}) do
        local match = Matches(common .. ' ' .. unit[1] .. ' ' .. unit[2], terms)
        table.insert(match and labels or other, unit[1])
    end
    if not labels[1] and not Matches(common, terms) then return end
    for _, label in ipairs(other) do table.insert(labels, label) end
    if table.getn(labels) > 4 then labels[4] = '+' .. (table.getn(labels) - 3) .. ' more units' end
    return {key = icon.key, name = icon.name, labels = labels}
end

local function Box(parent, x, y, w, h, colour)
    local b = Bitmap(parent)
    b:SetSolidColor(colour)
    b.Width:Set(L.ScaleNumber(w)); b.Height:Set(L.ScaleNumber(h))
    L.AtLeftTopIn(b, parent, x, y)
    return b
end
local function Text(parent, text, size, x, y, colour)
    local t = UI.CreateText(parent, text, size, UI.bodyFont)
    L.AtLeftTopIn(t, parent, x, y)
    t:SetColor(colour or 'ffe9ece9'); t:DisableHitTest()
    return t
end
local function Input(parent, x, y, width, limit)
    local e = Edit(parent)
    e.Width:Set(L.ScaleNumber(width)); e.Height:Set(L.ScaleNumber(26))
    L.AtLeftTopIn(e, parent, x, y)
    UI.SetupEditStd(e, 'ffe9ece9', 'ff080b10', 'ff000000', 'ff8adbe6', UI.bodyFont, 16, limit)
    return e
end
local function Button(parent, label, x, y, click)
    local b = UI.CreateButtonWithDropshadow(parent, '/BUTTON/medium/', label)
    L.AtLeftTopIn(b, parent, x, y)
    b.OnClick = click
    return b
end

function Open(parent)
    if window and not IsDestroyed(window) then return window end
    local content = Group(parent or GetFrame(0))
    content.Width:Set(L.ScaleNumber(720)); content.Height:Set(L.ScaleNumber(630))
    local background = Box(content, 0, 0, 720, 630, 'ff0c1016'); background:DisableHitTest()
    local popup = Popup(parent or GetFrame(0), content)
    window = popup
    local closed = popup.OnClosed
    popup.OnClosed = function(self) window = nil; closed(self) end
    Text(content, 'microchipIconMod', 24, 20, 12, 'ffb8e5e9')
    Text(content, '100% = current mod size. Apply changes live during the match.', 14, 20, 48)
    Text(content, 'Search by name, faction or tier (e.g. T2 Navy, Salem, BB). One size per shared icon.', 13, 20, 70, 'ffb0bac6')
    Text(content, 'Search', 14, 20, 105)
    local search = Input(content, 88, 101, 390, 64)
    Text(content, 'Icon', 14, 30, 140)
    Text(content, 'Unit and faction names', 14, 84, 140)
    Text(content, 'Scale', 14, 554, 140)

    local saved, draft = Scales.Load(), Scales.Load()
    local filtered, first, rows, rendering = {}, 0, {}, false
    local status = Text(content, '', 13, 20, 554, 'ffb8e5e9')
    local count = Text(content, '', 12, 500, 107, 'ffb0bac6')
    local function Pending()
        local changed = 0
        for _, icon in ipairs(Catalog) do
            if tonumber(draft[icon.key]) ~= saved[icon.key] then changed = changed + 1 end
        end
        status:SetText('Pending changes: ' .. changed .. ' icons')
    end
    local list = Group(content)
    list.Width:Set(L.ScaleNumber(660)); list.Height:Set(L.ScaleNumber(384))
    L.AtLeftTopIn(list, content, 20, 162)
    local refresh
    list.GetScrollValues = function(self, axis) return 0, table.getn(filtered), first, math.min(first + visibleRows, table.getn(filtered)) end
    list.ScrollSetTop = function(self, axis, top)
        first = math.max(0, math.min(math.max(0, table.getn(filtered) - visibleRows), math.floor(top)))
        refresh()
    end
    list.ScrollLines = function(self, axis, amount) self:ScrollSetTop(axis, first + amount) end
    list.ScrollPages = function(self, axis, amount) self:ScrollSetTop(axis, first + amount * visibleRows) end
    list.IsScrollable = function(self, axis) return table.getn(filtered) > visibleRows end
    for i = 1, visibleRows do
        local y = (i - 1) * 64
        local row = {}
        row.bg = Box(list, 0, y, 650, 64, math.mod(i, 2) == 0 and 'ff10151c' or 'ff151b23')
        row.bg:DisableHitTest()
        row.icon = Bitmap(list)
        row.icon.Width:Set(L.ScaleNumber(40)); row.icon.Height:Set(L.ScaleNumber(40))
        L.AtLeftTopIn(row.icon, list, 8, y + 12); row.icon:DisableHitTest()
        row.name = Text(list, '', 14, 64, y + 3)
        row.labels = {}
        for n = 1, 4 do
            local x = 64 + math.mod(n - 1, 2) * 217
            local top = y + 24 + math.floor((n - 1) / 2) * 18
            local label = Text(list, '', 12, x, top, 'ffb0c9da')
            label.Width:Set(L.ScaleNumber(212))
            if label.SetClipToWidth then label:SetClipToWidth(true) end
            row.labels[n] = label
        end
        row.edit = Input(list, 533, y + 19, 52, 5)
        row.percent = Text(list, '%', 14, 589, y + 22)
        local function Step(x, sign, delta)
            local button = Box(list, x, y + 19, 24, 26, 'ff294452')
            local caption = Text(list, sign, 16, x + 7, y + 21, 'ff96f6ff')
            button.HandleEvent = function(self, event)
                if event.Type == 'ButtonPress' and row.key then
                    local value = tonumber(row.edit:GetText()) or saved[row.key]
                    row.edit:SetText(tostring(math.max(25, math.min(400, math.floor(value) + delta))))
                    draft[row.key] = row.edit:GetText()
                    Pending()
                    return true
                end
                return false
            end
            return {button, caption}
        end
        row.minus = Step(503, '-', -5)
        row.plus = Step(611, '+', 5)
        row.edit.OnTextChanged = function(edit, text)
            if not rendering and row.key then draft[row.key] = edit:GetText(); Pending() end
        end
        row.edit.OnEnterPressed = function() return true end
        rows[i] = row
    end
    local scrollbar = UI.CreateVertScrollbarFor(list, 0, nil, 0, 0)
    refresh = function()
        rendering = true
        for i, row in ipairs(rows) do
            local icon = filtered[first + i]
            row.key = icon and icon.key or nil
            for n, label in ipairs(row.labels) do
                label:SetText(icon and icon.labels[n] or '')
            end
            for _, pair in ipairs({row.minus, row.plus}) do
                for _, control in ipairs(pair) do
                    if icon then control:Show() else control:Hide() end
                end
            end
            if icon then
                row.icon:SetTexture('/mods/Microchip-Icon-Mod/custom-strategic-icons/' .. icon.key .. '_rest.dds')
                row.name:SetText(icon.name)
                row.edit:SetText(tostring(draft[icon.key]))
                row.icon:Show(); row.edit:Show(); row.percent:Show()
            else
                row.name:SetText(''); row.icon:Hide(); row.edit:Hide(); row.percent:Hide()
            end
        end
        count:SetText(table.getn(filtered) .. ' / ' .. table.getn(Catalog) .. ' icons')
        rendering = false
    end
    local function Wheel(self, event)
        if event.Type == 'WheelRotation' then
            list:ScrollLines(nil, event.WheelRotation > 0 and -3 or 3)
            return true
        end
        return false
    end
    list.HandleEvent = Wheel
    for _, row in ipairs(rows) do
        local old = row.edit.HandleEvent
        row.edit.HandleEvent = function(self, event)
            if Wheel(self, event) then return true end
            return old(self, event)
        end
    end
    local function Filter()
        local query = string.lower(search:GetText() or '')
        local terms = {}
        for word in string.gfind(query, '%S+') do table.insert(terms, word) end
        filtered = {}
        for _, icon in ipairs(Catalog) do
            local result = Result(icon, terms)
            if result then table.insert(filtered, result) end
        end
        first = 0; refresh()
    end
    search.OnTextChanged = Filter
    Button(content, 'Reset Defaults', 10, 580, function()
        for _, icon in ipairs(Catalog) do draft[icon.key] = 100 end
        refresh(); Pending()
    end)
    Button(content, 'Apply', 392, 580, function()
        local ok, message = Scales.Apply(draft, true)
        if ok then saved = Scales.Load(); draft = Scales.Load(); refresh() end
        status:SetText(message)
        status:SetColor(ok and 'ffb8e5e9' or 'ffffa090')
    end)
    Button(content, 'Close', 550, 580, function() popup:Close() end)
    Filter(); Pending()
    return popup
end
