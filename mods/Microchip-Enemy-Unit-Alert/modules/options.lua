local UI = import('/lua/ui/uiutil.lua')
local L = import('/lua/maui/layouthelpers.lua')
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local Combo = import('/lua/ui/controls/combo.lua').Combo
local Edit = import('/lua/maui/edit.lua').Edit
local Popup = import('/lua/ui/controls/popups/popup.lua').Popup
local Config = import('/mods/Microchip-Enemy-Unit-Alert/modules/settings.lua')

local techLevels = {TECH1 = 'Tech 1', TECH2 = 'Tech 2', TECH3 = 'Tech 3'}

local function UnitTitle(bp, id)
    local name = Config.UnitName(bp, id)
    local role = LOC(bp.Description or '')
    if name == '' or name == id then name = role end
    if name == '' then name = 'Unnamed unit' end
    if role ~= '' and role ~= name then name = name .. ' - ' .. role end

    local level = 'Unclassified'
    for _, category in ipairs(bp.Categories or {}) do
        if category == 'EXPERIMENTAL' then
            level = 'Experimental'
            break
        end
        level = techLevels[category] or level
    end
    local faction = (bp.General or {}).FactionName or ''
    return name .. ' (' .. (faction ~= '' and faction .. ', ' or '') .. level .. ')', faction ~= '' and faction or 'Unspecified', level
end

function Open(parent)
    parent = parent or GetFrame(0)
    local panel = Group(parent)
    panel.Width:Set(L.ScaleNumber(640))
    panel.Height:Set(L.ScaleNumber(619))
    local bg = Bitmap(panel)
    bg:SetSolidColor('ff14212d')
    L.FillParent(bg, panel)
    bg:DisableHitTest()
    local popup = Popup(parent, panel)
    local function Label(text, size, x, y)
        local label = UI.CreateText(panel, text, size, UI.bodyFont)
        L.AtLeftTopIn(label, panel, x, y)
        label:DisableHitTest()
        return label
    end
    local function Check(text, x, y, checked, change)
        local box = UI.CreateCheckbox(panel, '/CHECKBOX/', text, true, 14)
        L.AtLeftTopIn(box, panel, x, y)
        box:SetCheck(checked, true)
        box.OnCheck = function(self, value) change(value) end
        return box
    end
    local function Button(text, x, y, click)
        local button = UI.CreateButtonWithDropshadow(panel, '/BUTTON/medium/', text)
        L.AtLeftTopIn(button, panel, x, y)
        button.OnClick = click
        return button
    end

    local saved = Config.Settings()
    local draft = {defaultBombers = saved.defaultBombers, enabled = saved.enabled, marker = saved.marker, ping = saved.ping, chat = saved.chat, units = {}}
    for id, value in pairs(saved.units) do draft.units[id] = value end
    Label('Microchip Enemy Unit Alert', 22, 18, 12)
    Check('Enable alerts', 420, 15, draft.enabled, function(v) draft.enabled = v end)
    Check('Map marker', 20, 55, draft.marker, function(v) draft.marker = v end)
    Check('F7 attack ping', 210, 55, draft.ping, function(v) draft.ping = v end)
    Check('Allied chat', 420, 55, draft.chat, function(v) draft.chat = v end)
    Label('Find unit by name, faction, role or ID', 14, 18, 96)
    local function DelayField(caption, value, labelX, inputX, y)
        Label(caption, 14, labelX, y + 5)
        local field = Edit(panel)
        field.Width:Set(L.ScaleNumber(70))
        field.Height:Set(L.ScaleNumber(24))
        L.AtLeftTopIn(field, panel, inputX, y)
        UI.SetupEditStd(field, 'ffffffff', 'ff223849', 'ff000000', 'ff59e0cf', UI.bodyFont, 15, 9)
        field:SetText(tostring(value))
        return field
    end
    local delay = DelayField('Per-unit delay (sec)', saved.repeatDelay, 20, 218, 472)
    local overall = DelayField('Overall F7 delay (sec)', saved.overallPingDelay, 332, 543, 472)
    local search = Edit(panel)
    search.Width:Set(L.ScaleNumber(600))
    search.Height:Set(L.ScaleNumber(24))
    L.AtLeftTopIn(search, panel, 20, 120)
    UI.SetupEditStd(search, 'ffffffff', 'ff223849', 'ff000000', 'ff59e0cf', UI.bodyFont, 15, 80)
    local catalog, factions, seenFaction = {}, {}, {}
    for _, id in ipairs(EntityCategoryGetUnitList(categories.SELECTABLE)) do
        local bp = __blueprints[id]
        if bp then
            local title, faction, level = UnitTitle(bp, id)
            if not seenFaction[faction] then
                seenFaction[faction] = true
                table.insert(factions, faction)
            end
            table.insert(catalog, {id = id, title = title, faction = faction, level = level, search = string.lower(title .. ' ' .. id)})
        end
    end
    table.sort(catalog, function(a, b) return a.search < b.search end)
    table.sort(factions)
    table.insert(factions, 1, 'All factions')
    local function DropDown(items, x)
        local combo = Combo(panel, 14, 8)
        combo.Width:Set(L.ScaleNumber(255))
        L.AtLeftTopIn(combo, panel, x, 153)
        combo:AddItems(items, 1)
        return combo
    end
    local factionFilter = DropDown(factions, 20)
    local levelFilter = DropDown({'All levels', 'Tech 1', 'Tech 2', 'Tech 3', 'Experimental', 'Unclassified'}, 335)
    local rows, matches, page = {}, {}, 1
    local pageLabel = Label('', 14, 286, 445)
    local previous, following
    local function Render()
        for _, row in ipairs(rows) do row:Destroy() end
        rows = {}
        local pages = math.max(1, math.ceil(table.getn(matches) / 8))
        page = math.max(1, math.min(page, pages))
        for index = (page - 1) * 8 + 1, math.min(page * 8, table.getn(matches)) do
            local entry = matches[index]
            local checked = Config.Selected(draft, entry.id, __blueprints[entry.id])
            table.insert(rows, Check(entry.title, 20, 199 + table.getn(rows) * 29, checked, function(value)
                draft.units[entry.id] = value
            end))
        end
        pageLabel:SetText(table.getn(matches) == 0 and 'No matches' or (page .. ' / ' .. pages))
        if page == 1 then previous:Disable() else previous:Enable() end
        if page == pages then following:Disable() else following:Enable() end
    end
    previous = Button('Previous', 10, 431, function() page = page - 1; Render() end)
    following = Button('Next', 448, 431, function() page = page + 1; Render() end)
    local function Filter()
        local query = string.lower(search:GetText() or '')
        local fi, faction = factionFilter:GetItem()
        local li, level = levelFilter:GetItem()
        matches = {}
        for _, entry in ipairs(catalog) do
            if (fi == 1 or entry.faction == faction) and (li == 1 or entry.level == level)
                and string.find(entry.search, query, 1, true) then
                table.insert(matches, entry)
            end
        end
        page = 1
        Render()
    end
    factionFilter.OnClick = Filter
    levelFilter.OnClick = Filter
    search.OnTextChanged = Filter
    Filter()
    Button('Clear all alerts', 10, 517, function()
        import('/lua/ui/game/gamemain.lua').MicrochipClearActiveAlerts()
    end)
    Button('Clear all alert rules', 10, 561, function()
        draft.units = {}
        draft.defaultBombers = false
        Render()
    end)
    Button('Clear markers', 268, 561, function()
        import('/lua/ui/game/gamemain.lua').MicrochipClearMarkers()
    end)
    local save = Button('Save', 268, 517, function()
        draft.repeatDelay = Config.ParseDelay(delay:GetText())
        draft.overallPingDelay = Config.ParseDelay(overall:GetText())
        if draft.repeatDelay and draft.overallPingDelay then
            Config.Save(draft)
            popup:Close()
        end
    end)
    local function ValidateDelays()
        if Config.ParseDelay(delay:GetText()) and Config.ParseDelay(overall:GetText()) then
            save:Enable()
        else
            save:Disable()
        end
    end
    delay.OnTextChanged = ValidateDelays
    overall.OnTextChanged = ValidateDelays
    Button('Cancel', 448, 517, function() popup:Close() end)
    return popup
end
