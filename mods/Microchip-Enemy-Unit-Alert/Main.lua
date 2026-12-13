function Main()
    UMT.Options.AddOptions('Microchip-Enemy-Unit-Alert', 'microchipEnemyUnitAlert', function(parent)
        return import('/mods/Microchip-Enemy-Unit-Alert/modules/options.lua').Open(parent)
    end)
end
