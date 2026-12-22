local Prefs = import('/lua/user/prefs.lua')
local Stamp = import('/mods/Microchip-Evil-Stamp/modules/stamp.lua')
local key = 'microchip_player_stamps'
local saved = Prefs.GetFromCurrentProfile(key) or {}
local designs = {'none', 'mc', 'husky', 'husky_face'}
local worker, refresh

function Open()
    local UI = import('/lua/ui/uiutil.lua')
    local L = import('/lua/maui/layouthelpers.lua')
    local Combo = import('/lua/ui/controls/combo.lua').Combo
    local panel = import('/lua/maui/bitmap.lua').Bitmap(GetFrame(0))
    panel:SetSolidColor('ff131e27')
    L.SetDimensions(panel, 430, 250)
    local popup = import('/lua/ui/controls/popups/popup.lua').Popup(GetFrame(0), panel)
    local title = UI.CreateText(panel, 'Commander stamp assignments', 20, UI.titleFont)
    L.AtLeftTopIn(title, panel, 18, 14)
    local names = {}
    for _, army in pairs(GetArmiesTable().armiesTable) do
        if army.human and not army.civilian then table.insert(names, army.nickname) end
    end
    table.sort(names)
    local function dropdown(label, items, y)
        local caption = UI.CreateText(panel, label, 14, UI.bodyFont)
        L.AtLeftTopIn(caption, panel, 18, y)
        local box = Combo(panel, 15, 8)
        L.AtLeftTopIn(box, panel, 120, y-4)
        L.SetWidth(box, 275)
        box:AddItems(items, 1)
        return box
    end
    if names[1] then
        local players = dropdown('Player', names, 70)
        local stamps = dropdown('Stamp', {'No stamp', 'MC Chip', 'Drunk Husky', 'Husky'}, 125)
        local selected
        local function selectPlayer(index)
            selected = string.lower(names[index])
            local design = saved[selected]
            for i, id in ipairs(designs) do
                if id == design then return stamps:SetItem(i) end
            end
            stamps:SetItem(1)
        end
        players.OnClick = function(self, index) selectPlayer(index) end
        stamps.OnClick = function(self, index)
            saved[selected] = index ~= 1 and designs[index] or nil
            Prefs.SetToCurrentProfile(key, saved)
            if refresh then refresh() end
        end
        selectPlayer(1)
    end
    local close = UI.CreateButtonStd(panel, '/scx_menu/small-btn/small', 'Done', 16, 2)
    L.AtHorizontalCenterIn(close, panel)
    L.AtBottomIn(close, panel, 14)
    close.OnClick = function() popup:Close() end
end

local function IsCommander(unit)
    return unit and not unit:IsDead() and EntityCategoryContains(categories.COMMAND, unit)
end

-- Only look up commanders for outstanding assignments. Allied IDs are hints, not authority.
local function FindTargets(pending, alliedIds, focus, avatars, canScan)
    local targets, missing = {}, {}
    for _, unit in ipairs(avatars) do
        if pending[unit:GetArmy()] and IsCommander(unit) then targets[unit:GetArmy()] = unit end
    end
    local info = GetRolloverInfo()
    local hover = info and info.userUnit
    if IsCommander(hover) and pending[hover:GetArmy()] then targets[hover:GetArmy()] = hover end
    for army in pairs(pending) do
        if not targets[army] and army ~= focus and IsAlly(focus, army) then
            local unit = alliedIds[army] and GetUnitById(alliedIds[army])
            if IsCommander(unit) and unit:GetArmy() == army then
                targets[army] = unit
            elseif canScan then
                missing[army] = true
            end
        end
    end
    if not next(missing) then return targets, false end
    -- Only use allied records FAF delivered to this UI. Stop once every missing ally is found.
    for id in pairs(UnitData or {}) do
        local unit = GetUnitById(id)
        local army = unit and unit:GetArmy()
        if missing[army] and IsCommander(unit) then
            alliedIds[army], targets[army], missing[army] = id, unit, nil
            if not next(missing) then break end
        end
    end
    return targets, true
end

function Start()
    if worker then KillThread(worker); worker = nil end
    local done, alliedIds = {}, {}
    local pending
    local advertise = SessionIsMultiplayer()
    local lastScan = -100
    local main = import('/lua/ui/game/gamemain.lua')
    main.RegisterChatFunc(function(sender, data)
        if type(data.id) ~= 'number' then return end
        for army, player in pairs(GetArmiesTable().armiesTable) do
            if player.nickname == sender and IsAlly(GetFocusArmy(), army) then
                alliedIds[army] = data.id
                return
            end
        end
    end, 'MicrochipStampCommander')
    local function Watch()
        while not SessionIsGameOver() do
            WaitSeconds(1)
            local tick, focus = GameTick(), GetFocusArmy()
            if tick >= 1200 and focus > 0 and not IsObserver() then
                if not pending then
                    pending = {}
                    if next(saved) then
                        for army, player in pairs(GetArmiesTable().armiesTable) do
                            if player.human and not done[army] then pending[army] = saved[string.lower(player.nickname)] end
                        end
                    end
                end
                if not advertise and not next(pending) then break end
                local avatars = GetArmyAvatars() or {}
                -- Other tracker users can have a mapping for us even when our own list is empty.
                if advertise then
                    for _, unit in ipairs(avatars) do
                        if unit:GetArmy() == focus and IsCommander(unit) then
                            advertise = false
                            local allies = import('/lua/ui/game/chat/ChatController.lua').FindClients()
                            if allies[1] then SessionSendChatMessage(allies, {
                                Identifier='MicrochipStampCommander', id=unit:GetEntityId()}) end
                            break
                        end
                    end
                end
                if next(pending) then
                    local targets, scanned = FindTargets(pending, alliedIds, focus, avatars, tick - lastScan >= 100)
                    if scanned then lastScan = tick end
                    for army, unit in pairs(targets) do
                        if Stamp.Beside(pending[army], unit:GetPosition()) then
                            done[army], pending[army] = true, nil
                            break
                        end
                    end
                end
                if not advertise and not next(pending) then break end
            end
        end
        worker = nil
    end
    -- An edit in the picker wakes an idle watcher and invalidates its cached assignments.
    refresh = function()
        pending = nil
        if not worker and (advertise or next(saved)) then worker = ForkThread(Watch) end
    end
    refresh()
end
