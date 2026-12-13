name='Microchip Local Client Test Recorder'
uid='203f10b8-4547-4ae7-9483-77fa4c1cdb20'
version=2
author='Microchip'
ui_only=true
exclusive=false
selectable=true
description = [[
Record connection data in your local game log to help investigate multiplayer slowdowns.

Features
- Samples live multiplayer sessions every two seconds. Skips replays.
- Records player names, connection status, ping, quiet time and maximum simulation speed.
- Includes wait times, command buffers and game rates when the engine provides them.
- Leaves networking and simulation settings unchanged.
- Includes a separate Eco Sharing panel test with sample allies for local testing.

Configuration
Enable microchip_client_test_recording in your test preferences. Search the game log for MicrochipNetDiag. Extra measurements require a compatible faf-re build. Use microchip_eco_test only in a local Eco Sharing test session.

Mod Type
UI only. Other players do not need to install this mod.]]

icon = "/mods/Microchip-Client-Test/icon.png"
