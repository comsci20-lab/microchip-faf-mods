local ink = import('/mods/Microchip-Evil-Stamp/modules/ink.lua')
local share = PaintingCanvasAdapter.SharePaintingBrushStroke
PaintingCanvasAdapter.SharePaintingBrushStroke = function(self, stroke)
    local result = share(self, stroke)
    ink.Record(table.getn(stroke.Samples.CoordinatesX))
    return result
end
