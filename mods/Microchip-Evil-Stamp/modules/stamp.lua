local Drawing = import('/mods/Microchip-Evil-Stamp/modules/drawing.lua')
local WorldViews = import('/lua/ui/game/worldview.lua')
local L = import('/lua/maui/layouthelpers.lua')
local CreateStroke = import('/lua/ui/game/painting/BrushStroke.lua').CreateBrushStroke
local lastStamp = -100

local function Feedback(text)
    LOG('Microchip MC Stamp: '..text)
    return false
end

function Prepare(design,mouse)
    mouse=mouse or GetMouseScreenPos()
    local view,depth
    for _,candidate in pairs(WorldViews.GetWorldViews()) do
        if not IsDestroyed(candidate) and not candidate:IsHidden() and candidate:HitTest(mouse[1],mouse[2]) then
            if not view or candidate.Depth()>depth then view=candidate; depth=candidate.Depth() end
        end
    end
    if not view then return Feedback('Move the cursor over the battlefield.') end
    local canvas=view.PaintingCanvas
    if not canvas or IsDestroyed(canvas) or not canvas.Adapter then return Feedback('Painting is not available in this view.') end
    if not canvas:IsEnabledByGameOptions() then return Feedback('Enable painting in Options > Interface first.') end
    if import('/lua/ui/game/gamemain.lua').gameUIHidden then return false end
    if import('/lua/ui/game/commandmode.lua').InCommandMode() then return Feedback('Finish the active placement command first.') end

    local info=SessionGetScenarioInfo()
    local size=info and info.size
    local samples,reason=Drawing.Project(function(x,y) return UnProject(view,{x,y}) end,
        mouse,L.ScaleNumber(2),{view.Left(),view.Top(),view.Right(),view.Bottom()},size,design)
    if not samples then return Feedback(reason) end
    local armies=GetArmiesTable().armiesTable or {}
    local army=armies[GetFocusArmy()]
    local colour=army and army.color or 'ffffffff'
    return {samples=samples,canvas=canvas,colour=colour}
end

function Publish(prepared)
    if not prepared or IsDestroyed(prepared.canvas) then return false end
    if not prepared.canvas:IsEnabledByGameOptions() then return Feedback('Painting is disabled.') end
    local now=CurrentTime()
    if now<lastStamp then lastStamp=-100 end
    if now-lastStamp<5 then return Feedback('Wait five seconds between stamps.') end
    lastStamp=now
    for _,points in ipairs(prepared.samples) do
        local stroke=CreateStroke(points,prepared.colour)
        prepared.canvas.Adapter:SharePaintingBrushStroke(stroke)
        stroke:Destroy()
    end
    return true
end

-- Keep the prepared world coordinates while waiting, including for brief sightings.
local waiting = {}
local worker

local function TryNext()
    local prepared = waiting[1]
    if not prepared then return end
    if IsDestroyed(prepared.canvas) then
        table.remove(waiting, 1)
        return
    end
    if not prepared.canvas:IsEnabledByGameOptions() then return end
    local now = CurrentTime()
    if now >= lastStamp and now - lastStamp < 5 then return end
    if not import('/mods/Microchip-Evil-Stamp/modules/ink.lua').Fits(prepared.samples) then return end
    if Publish(prepared) then table.remove(waiting, 1) end
end

function Request(prepared)
    if not prepared then return false end
    table.insert(waiting, prepared)
    if not worker then
        TryNext()
        if waiting[1] then
            worker = ForkThread(function()
                while waiting[1] do
                    WaitSeconds(0.5)
                    TryNext()
                end
                worker = nil
            end)
        end
    end
    return true
end

function Stamp(design,mouse)
    return Request(Prepare(design,mouse))
end

-- Use a fixed map footprint for automatic stamps even when the ACU is off camera.
function Beside(design, position)
    local size = SessionGetScenarioInfo().size
    local x = position[1] + 11
    if x + 9 > size[1] then x = position[1] - 11 end
    local z = math.max(7, math.min(size[2] - 7, position[3]))
    local samples = Drawing.Project(function(px, pz) return {px, position[2], pz} end,
        {x, z}, 0.1, {-2, -2, size[1]+2, size[2]+2}, size, design)
    if not samples then return false end
    for _, view in pairs(WorldViews.GetWorldViews()) do
        local canvas = view.PaintingCanvas
        if canvas and not IsDestroyed(canvas) and canvas.Adapter and canvas:IsEnabledByGameOptions() then
            local player = GetArmiesTable().armiesTable[GetFocusArmy()]
            if player then return Request({samples=samples, canvas=canvas, colour=player.color}) end
        end
    end
    return false
end
