# Microchip Lobby Ready Alert

Copy the `Microchip-Lobby-Ready-Alert` folder to your FAF user `mods` directory, enable the mod in FAF, and open a new multiplayer lobby. Use a Windows faf-re build that includes the lobby ready alert hook and `SC_FlashGameWindow` command.

When you are the last seated human to ready up, the game waits one second, flashes the Windows title bar and taskbar button once, and plays the incoming-transmission sound. The sound repeats every two seconds until you ready up, another player unreadies, you switch to observer or the lobby closes. At least one other human must be seated. AI, observers and empty slots do not count.
