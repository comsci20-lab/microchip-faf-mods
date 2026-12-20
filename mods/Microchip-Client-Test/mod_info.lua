name='microchipLocalClientTestRecorder'
uid='203f10b8-4547-4ae7-9483-77fa4c1cdb20'
version=3
author='Microchip'
ui_only=true
exclusive=false
selectable=true
description = [[
Record connection data in your local game log to investigate multiplayer slowdowns. Recording starts off. Choose a short summary or detailed readings for each player.

Features
- Light mode logs one summary every five seconds with game speed, connected peers and the highest ping, quiet time and available wait percentage. It omits names.
- Detailed mode logs player names, connection status, ping, quiet time and maximum simulation speed every two seconds.
- Includes wait times, command buffers and game rates in detailed mode when the engine provides them.
- Skips replays and lets the built-in recorder take over when enabled.
- Leaves networking and simulation settings unchanged.
- Includes a separate Eco Sharing panel test with sample allies for local testing.

Configuration
In your test preferences, set microchip_client_test_recording = 'light' for summaries, true or 'detailed' for detailed logs, or false to turn it off. Search the game log for MicrochipNetDiag. Extra readings require a compatible faf-re build. If its built-in recorder is active, set microchip_network_diagnostics = false to use this mod's modes. Use microchip_eco_test only in a local test session with Eco Sharing and a compatible engine.

Mod Type
UI only. Other players do not need to install this mod.]]

icon = "/mods/Microchip-Client-Test/icon.png"
