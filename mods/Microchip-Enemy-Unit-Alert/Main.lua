function Main()
    UMT.Options.AddOptions('Microchip-Enemy-Unit-Alert', 'Microchip Enemy Unit Alert', function(parent)
        return import('/mods/Microchip-Enemy-Unit-Alert/modules/options.lua').Open(parent)
    end)
end
