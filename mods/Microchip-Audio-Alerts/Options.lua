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
    panel.Width:Set(L.ScaleNumber(520)); panel.Height:Set(L.ScaleNumber(354))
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
    local status = Text('Preview a warning. One voice plays at a time.', 14, 22, 145, 'ffb3cbd7')
    local function Preview(index)
        return function()
            if Alerts.Play(index) then
                status:SetText('Low below 10% storage. Depleted at zero.')
            else
                status:SetText('Wait for the current warning to finish.')
            end
        end
    end
    Button('Energy low', 35, 175, Preview(1))
    Button('Mass low', 315, 175, Preview(2))
    Button('Energy depleted', 35, 223, Preview(3))
    Button('Mass depleted', 315, 223, Preview(4))
    Button('Save', 35, 290, function() Alerts.Save(seconds); popup:Close() end)
    Button('Cancel', 315, 290, function() popup:Close() end)
    return popup
end

function Main()
    UMT.Options.AddOptions('Microchip-Audio-Alerts', 'Microchip Audio Alerts', Open)
end
