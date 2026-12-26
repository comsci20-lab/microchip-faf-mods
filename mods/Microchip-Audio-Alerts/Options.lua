local UI = import('/lua/ui/uiutil.lua')
local L = import('/lua/maui/layouthelpers.lua')
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local Popup = import('/lua/ui/controls/popups/popup.lua').Popup
local Alerts = import('/mods/Microchip-Audio-Alerts/modules/alerts.lua')
local window

local function Open(parent)
    if window and not IsDestroyed(window) then return window end
    parent = parent or GetFrame(0)
    local panel = Group(parent)
    panel.Width:Set(L.ScaleNumber(520)); panel.Height:Set(L.ScaleNumber(476))
    local bg = Bitmap(panel); bg:SetSolidColor('ff0c1520'); L.FillParent(bg, panel); bg:DisableHitTest()
    local popup = Popup(parent, panel)
    window = popup
    local oldClosed = popup.OnClosed
    popup.OnClosed = function(self) window = nil; oldClosed(self) end
    local function Text(value, size, x, y, color)
        local text = UI.CreateText(panel, value, size, UI.bodyFont)
        text:SetColor(color or 'ffffffff'); L.AtLeftTopIn(text, panel, x, y); text:DisableHitTest()
        return text
    end
    local function Button(label, x, y, action)
        local button = UI.CreateButtonStd(panel, '/BUTTON/medium/', label, 12)
        L.AtLeftTopIn(button, panel, x, y)
        button.OnClick = action
    end
    Text('Microchip Audio Alerts', 21, 22, 16, 'ff59e0cf')
    Text('Repeat delay for energy and mass (1-60 seconds)', 15, 22, 55)
    local seconds = Alerts.Delay()
    local value = Text('', 18, 215, 98)
    local function Change(delta)
        seconds = math.max(1, math.min(60, seconds + delta))
        value:SetText(tostring(seconds) .. (seconds == 1 and ' second' or ' seconds'))
    end
    Change(0)
    Button('- 1 second', 35, 88, function() Change(-1) end)
    Button('+ 1 second', 315, 88, function() Change(1) end)
    local status = Text('Tick alerts to enable them. Preview plays even when off.', 14, 22, 145, 'ffb3cbd7')
    local function Preview(index)
        return function()
            if Alerts.Play(index) then
                status:SetText('Low below 10%. Depleted at zero. Full at 100%.')
            else
                status:SetText('Wait for the current warning to finish.')
            end
        end
    end
    local selected = {}
    local function AlertRow(index, label)
        local top = 173 + (index - 1) * 46
        selected[label] = Alerts.Enabled(index)
        local box = UI.CreateCheckbox(panel, '/CHECKBOX/', label, true, 14)
        L.AtLeftTopIn(box, panel, 35, top + 8)
        box:SetCheck(selected[label], true)
        box.OnCheck = function(self, checked) selected[label] = checked end
        Button('Preview', 315, top, Preview(index))
    end
    for index, label in ipairs(Alerts.Choices()) do AlertRow(index, label) end
    Button('Save', 35, 418, function() Alerts.Save(seconds, selected); popup:Close() end)
    Button('Cancel', 315, 418, function() popup:Close() end)
    return popup
end

function Main()
    UMT.Options.AddOptions('Microchip-Audio-Alerts', 'Microchip Audio Alerts', Open)
end
