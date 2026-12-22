local UIUtil=import('/lua/ui/uiutil.lua')
local Layout=import('/lua/maui/layouthelpers.lua')
local Bitmap=import('/lua/maui/bitmap.lua').Bitmap
local Stamp=import('/mods/Microchip-Evil-Stamp/modules/stamp.lua')
local window

function Close()
    if window then
        RemoveInputCapture(window)
        window:Destroy()
        window=nil
    end
end

function Toggle()
    if window and not IsDestroyed(window) then Close(); return end
    local mouse=GetMouseScreenPos()
    -- Capture terrain positions before the menu takes focus or the camera moves.
    local choices={{id='mc',label='MC Chip'}, {id='husky',label='Drunk Husky'}, {id='husky_face',label='Husky'}}
    local prepared={}
    for _,choice in ipairs(choices) do
        prepared[choice.id]=Stamp.Prepare(choice.id,mouse)
    end
    window=Bitmap(GetFrame(0),UIUtil.UIFile('/scx_menu/panel-brd/panel_brd_m.dds'))
    local panel=window
    panel.Width:Set(410); panel.Height:Set(355)
    panel.Depth:Set(GetFrame(0):GetTopmostDepth()+10)
    panel.cover=UIUtil.CreateWorldCover(panel)
    panel.border=UIUtil.CreateSCXMenuPanelBorder(panel)
    local function text(value,size,y)
        local label=UIUtil.CreateText(panel,value,size,UIUtil.bodyFont)
        Layout.AtTopIn(label,panel,y); Layout.AtHorizontalCenterIn(label,panel)
        return label
    end
    text('Player Logo Stamps',22,8)
    text('Stamp at your original cursor position',14,40)
    local function button(label,y,callback,offset)
        local control=UIUtil.CreateButtonStd(panel,'/scx_menu/small-btn/small',label,16,2)
        Layout.AtTopIn(control,panel,y); Layout.AtHorizontalCenterIn(control,panel,offset)
        control.OnClick=callback
        return control
    end
    for index,choice in ipairs(choices) do
        local id=choice.id
        local drawing=prepared[id]
        local function selectStamp()
            if not drawing then return end
            Close()
            Stamp.Request(drawing)
        end
        local control=button(choice.label,70+(index-1)*50,selectStamp,25)
        local icon=Bitmap(panel,'/mods/Microchip-Evil-Stamp/icons/'..id..'.dds')
        Layout.SetDimensions(icon,40,40)
        Layout.LeftOf(icon,control,10)
        Layout.AtVerticalCenterIn(icon,control)
        icon.HandleEvent=function(self,event)
            if event.Type=='ButtonPress' and event.Modifiers.Left then
                selectStamp()
                return true
            end
        end
        if not drawing then
            control:Disable()
            icon:SetAlpha(0.35)
        end
    end
    button('Player assignments',220,function()
        Close()
        import('/mods/Microchip-Evil-Stamp/modules/assignments.lua').Open()
    end)
    button('Cancel',280,Close)
    panel.HandleEvent=function(self,event)
        if event.Type=='KeyDown' and event.KeyCode==UIUtil.VK_ESCAPE then Close(); return true end
    end
    Layout.AtCenterIn(panel,GetFrame(0))
    AddInputCapture(panel)
end
