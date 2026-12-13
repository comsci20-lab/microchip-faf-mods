function Main()
    UMT.Options.AddOptions('Microchip-Chat-Mention', 'microchipChatToaster', function(parent)
        return import('/mods/Microchip-Chat-Mention/modules/options.lua').Open(parent)
    end)
end
