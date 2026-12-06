local Prefs = import('/lua/user/prefs.lua')
local Stamp = import('/mods/Microchip-Evil-Stamp/modules/stamp.lua')
local key = 'microchip_player_stamps'
local saved = Prefs.GetFromCurrentProfile(key) or {}
local designs = {'none', 'mc', 'husky'}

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
        local stamps = dropdown('Stamp', {'No stamp', 'MC Chip', 'Drunk Husky'}, 125)
        local selected
        local function selectPlayer(index)
            selected = string.lower(names[index])
            local design = saved[selected]
            stamps:SetItem(design == 'mc' and 2 or design == 'husky' and 3 or 1)
        end
        players.OnClick = function(self, index) selectPlayer(index) end
        stamps.OnClick = function(self, index)
            saved[selected] = index ~= 1 and designs[index] or nil
            Prefs.SetToCurrentProfile(key, saved)
        end
        selectPlayer(1)
    end
    local close = UI.CreateButtonStd(panel, '/scx_menu/small-btn/small', 'Done', 16, 2)
    L.AtHorizontalCenterIn(close, panel)
    L.AtBottomIn(close, panel, 14)
    close.OnClick = function() popup:Close() end
end

function Start()
    local done, alliedIds = {}, {}
    local advertised = false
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
    ForkThread(function()
        while not SessionIsGameOver() do
            WaitSeconds(1)
            local focus = GetFocusArmy()
            if GameTick() >= 1200 and focus > 0 and not IsObserver() then
                local armies = GetArmiesTable().armiesTable
                local targets = {}
                local function consider(unit)
                    if not unit or unit:IsDead() or not EntityCategoryContains(categories.COMMAND, unit) then return end
                    local army = unit:GetArmy()
                    local player = armies[army]
                    if player and player.human and not done[army] and saved[string.lower(player.nickname)] then
                        targets[army] = unit
                    end
                end
                for _, unit in ipairs(GetArmyAvatars() or {}) do
                    consider(unit)
                    if not advertised and SessionIsMultiplayer() and unit:GetArmy() == focus
                        and EntityCategoryContains(categories.COMMAND, unit) then
                        advertised = true
                        local allies = import('/lua/ui/game/chat/ChatController.lua').FindClients()
                        if allies[1] then SessionSendChatMessage(allies, {
                            Identifier='MicrochipStampCommander', id=unit:GetEntityId()}) end
                    end
                end
                local pending, missingAlly = false, false
                for army, player in pairs(armies) do
                    if player.human and not done[army] and saved[string.lower(player.nickname)] then
                        pending = true
                        if IsAlly(focus, army) and army ~= focus and not alliedIds[army] then missingAlly = true end
                    end
                end
                if pending then
                    for army, id in pairs(alliedIds) do
                        local unit = GetUnitById(id)
                        if unit and unit:GetArmy() == army and IsAlly(focus, army) then consider(unit) end
                    end
                    -- UnitData contains records FAF has delivered to this UI. Use allied records only.
                    if missingAlly and GameTick() - lastScan >= 100 then
                        lastScan = GameTick()
                        for id in pairs(UnitData or {}) do
                            local unit = GetUnitById(id)
                            if unit and IsAlly(focus, unit:GetArmy()) and not unit:IsDead()
                                and EntityCategoryContains(categories.COMMAND, unit) then
                                alliedIds[unit:GetArmy()] = id
                                consider(unit)
                            end
                        end
                    end
                    local info = GetRolloverInfo()
                    if info then consider(info.userUnit) end
                    for army, unit in pairs(targets) do
                        if Stamp.Beside(saved[string.lower(armies[army].nickname)], unit:GetPosition()) then
                            done[army] = true
                            break
                        end
                    end
                end
            end
        end
    end)
end
