name = 'microchipAdvancedF11'
uid = 'c1a64e93-148b-4ac3-9152-308879f11401'
version = 13
description = [[
Press F11 to check player connections and simulation speed. Compatible FAF-RE builds also show how long the game waited for each player.

Features
- See direct, relay or Steam connections, packet loss and resends when FAF-RE reports them.
- Rank connected players by total time your game waited for them. Disconnected players appear last.
- Compare recent wait percentage, longest wait, total and average wait, and current ping.
- See each player's maximum simulation speed with the slowest highlighted.
- Refresh changed readings twice a second while F11 is open. Player names follow Microchip Team Colour Bands when enabled.
- Optionally reply to 'who is lagging?' in chat with measured waits and available link loss. Packet loss alone does not identify who stalled the game.

Configuration
Press F11 to open or close Connectivity. Enable the chat bot in UI Mods Options. Classic FAF shows basic connectivity. FAF-RE adds link details through ScfaNet_Links. Wait timing requires the waits table or the Microchip fafReNetwork extension.

Mod Type
UI only. Other players do not need to install this mod.]]
author = 'Microchip'
exclusive = false
ui_only = true
selectable = true
enabled = true

__umt = true
icon = "/mods/Microchip-F11-Lag-Connectivity-Screen/icon.png"
