-- MC chip: continuous square-and-pins outline, then M and C.
Paths = {
    {{-40,-40}, {-20,-40}, {-20,-58}, {-20,-40}, {0,-40}, {0,-58}, {0,-40}, {20,-40}, {20,-58}, {20,-40}, {40,-40}, {40,-20}, {58,-20}, {40,-20}, {40,0}, {58,0}, {40,0}, {40,20}, {58,20}, {40,20}, {40,40}, {20,40}, {20,58}, {20,40}, {0,40}, {0,58}, {0,40}, {-20,40}, {-20,58}, {-20,40}, {-40,40}, {-40,20}, {-58,20}, {-40,20}, {-40,0}, {-58,0}, {-40,0}, {-40,-20}, {-58,-20}, {-40,-20}, {-40,-40}},
    {{-27,17}, {-27,-17}, {-13,-2}, {1,-17}, {1,17}},
    {{27,-17}, {10,-17}, {10,17}, {27,17}},
}

-- Simplified husky ears, face mask, sleepy eyes, crooked smile and beer mug.
HuskyPaths = {
    {{-37,-9}, {-43,-49}, {-21,-33}, {0,-38}, {22,-33}, {43,-49}, {38,-7}, {32,20}, {17,35}, {-15,35}, {-32,20}, {-37,-9}},
    {{-37,-9}, {-23,-19}, {-10,-7}, {-17,10}, {0,23}, {17,10}, {11,-7}, {25,-19}, {38,-7}},
    {{-29,-8}, {-10,-1}, {-19,4}, {-27,0}},
    {{12,-7}, {27,4}, {20,-1}, {29,-10}},
    {{-7,12}, {7,12}, {0,19}, {-7,12}},
    {{-17,22}, {-9,28}, {7,24}, {17,17}},
    {{-2,27}, {1,39}, {7,42}, {13,38}, {11,24}},
    {{-26,29}, {-32,45}, {0,56}, {28,45}, {24,30}},
    {{39,18}, {63,8}, {76,40}, {52,50}, {39,18}, {39,11}, {45,13}, {48,5}, {54,10}, {57,3}, {63,8}},
    {{66,16}, {76,12}, {83,30}, {73,34}},
    {{39,18}, {34,20}, {32,29}, {29,34}},
    {{27,-31}, {30,-36}, {33,-31}, {27,-31}},
    {{-7,-51}, {-4,-57}, {-1,-51}, {5,-50}, {0,-46}, {1,-40}, {-4,-43}, {-9,-40}, {-8,-46}, {-13,-50}, {-7,-51}},
}

-- Keep 'husky' for existing Drunk Husky assignments. The new face is a separate stamp.
local huskyFace = {
    {{-15,-31}, {15,-31}, {30,-58}, {36,-58}, {45,-32}, {45,-16}, {39,-16},
     {49,-2}, {49,9}, {53,14}, {53,30}, {47,30}, {47,40}, {39,39}, {39,48},
     {19,48}, {13,58}, {-13,58}, {-19,48}, {-39,48}, {-39,39}, {-47,40},
     {-47,30}, {-53,30}, {-53,14}, {-49,9}, {-49,-2}, {-39,-16}, {-45,-16},
     {-45,-32}, {-36,-58}, {-30,-58}, {-15,-31}},
    {{0,-20}, {0,3}},
    {{0,43}, {-3,43}, {-8,37}, {-7,35}, {7,35}, {8,37}, {3,43}, {0,43}, {0,51}},
    {{-5,51}, {5,51}},
}
-- Mirror the inner ear, cheek, mask, eye and pupil about the forehead stripe.
for _,side in ipairs({-1,1}) do
    table.insert(huskyFace, {{39*side,-24}, {31*side,-41}, {23*side,-27}})
    table.insert(huskyFace, {{42*side,21}, {42*side,10}, {32*side,16}, {32*side,22}})
    table.insert(huskyFace, {{19*side,48}, {23*side,42}, {20*side,32}, {6*side,19},
        {6*side,-1}, {11*side,-12}, {17*side,-12}, {20*side,-5}, {33*side,-1}, {30*side,3}, {6*side,9}})
    table.insert(huskyFace, {{26*side,4}, {26*side,11}, {24*side,14}, {6*side,14}})
    table.insert(huskyFace, {{18*side,7}, {18*side,11}})
end

Designs = {mc = Paths, husky = HuskyPaths, husky_face = huskyFace}

local function Finite(n)
    return type(n)=='number' and n==n and n-n==0
end

-- Validate the whole stamp before publishing anything. No partial drawings or limit bypass.
function Project(unproject,mouse,scale,viewBounds,mapSize,design)
    local result,total={},0
    if not Finite(scale) or scale<=0 then return nil,'Invalid drawing size.' end
    local paths=Designs[design or 'mc']
    if not paths then return nil,'Unknown logo.' end
    for _,path in ipairs(paths) do
        local count=table.getn(path)
        total=total+count
        if count<2 or count>128 or total>128 then return nil,'Drawing exceeds the normal point budget.' end
        local samples={CoordinatesX={},CoordinatesY={},CoordinatesZ={}}
        for _,point in ipairs(path) do
            local sx,sy=mouse[1]+point[1]*scale,mouse[2]+point[2]*scale
            if sx<viewBounds[1]+2 or sx>viewBounds[3]-2 or sy<viewBounds[2]+2 or sy>viewBounds[4]-2 then
                return nil,'Move the cursor farther from the edge of the view.'
            end
            local world=unproject(sx,sy)
            if not world or not Finite(world[1]) or not Finite(world[2]) or not Finite(world[3]) then
                return nil,'Move the cursor onto the map.'
            end
            if mapSize and mapSize[1] and mapSize[2] and
                (world[1]<0 or world[3]<0 or world[1]>mapSize[1] or world[3]>mapSize[2]) then
                return nil,'Move the cursor farther inside the map.'
            end
            table.insert(samples.CoordinatesX,world[1])
            table.insert(samples.CoordinatesY,world[2])
            table.insert(samples.CoordinatesZ,world[3])
        end
        table.insert(result,samples)
    end
    return result
end
