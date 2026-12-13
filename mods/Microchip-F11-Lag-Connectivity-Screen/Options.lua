function Main()
    UMT.Options.AddOptions('Microchip-F11-Lag-Connectivity-Screen', 'Microchop advanced F11', function(parent)
        return import('/mods/Microchip-F11-Lag-Connectivity-Screen/modules/options.lua').Open(parent)
    end)
end
