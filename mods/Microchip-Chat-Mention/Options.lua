function Main()
    UMT.Options.AddOptions('Microchip-Chat-Mention', 'Microchip chat toaster', function(parent)
        return import('/mods/Microchip-Chat-Mention/modules/options.lua').Open(parent)
    end)
end
