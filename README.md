# Microchip FAF Mods

Standalone mods for Forged Alliance Forever, by Microchip.

**[Download releases](https://github.com/comsci20-lab/microchip-faf-mods/releases)**

| Icon | Mod | Folder | Requirements / purpose |
|---|---|---|---|
| <img src="mods/Microchip-APM-Tracker/icon.png" width="56" alt=""> | microchipApmTracker | `Microchip-APM-Tracker` | UI-only rolling unit-order APM for you and other tracker users on the classic scoreboard. |
| <img src="mods/Microchip-Chat-Mention/icon.png" width="56" alt=""> | microchipChatToaster | `Microchip-Chat-Mention` | Chat mention popups; UI Mod Tools for options |
| <img src="mods/Microchip-Client-Test/icon.png" width="56" alt=""> | microchipLocalClientTestRecorder | `Microchip-Client-Test` | Passive local diagnostics; extra metrics need the updated engine |
| <img src="mods/Microchip-Economy-Middle-Alerts/icon.png" width="56" alt=""> | microchipEconomyMiddleAlerts | `Microchip-Economy-Middle-Alerts` | Audible mass and energy warnings for EconomyMiddle or the default UI |
| <img src="mods/Microchip-Eco-Sharing/icon.png" width="56" alt=""> | microchipEcoSharing | `Microchip-Eco-Sharing` | Unranked games only. The host enables this simulation mod in the lobby to allow surplus sharing with allies. |
| <img src="mods/Microchip-Lobby-Ready-Alert/icon.png" width="56" alt=""> | microchipLobbyReadyAlert | `Microchip-Lobby-Ready-Alert` | Beeps every two seconds when you're the last seated human to ready up |
| <img src="mods/Microchip-Evil-Stamp/icon.png" width="56" alt=""> | microchipLogoStamps | `Microchip-Evil-Stamp` | Ctrl+Shift+L: MC Chip, Drunk Husky or Husky; painting enabled |
| <img src="mods/Microchip-F11-Lag-Connectivity-Screen/icon.png" width="56" alt=""> | microchipAdvancedF11 | `Microchip-F11-Lag-Connectivity-Screen` | Sorted by total wait; optional "who is lagging?" chat bot (UI Mod Tools); wait metrics require the updated engine |
| <img src="mods/Microchip-Icon-Mod/icon.png" width="56" alt=""> | microchipIconMod | `Microchip-Icon-Mod` | Ctrl+Shift+I opens icon settings. Classic FAF scales all icons together. Individual resizing requires a FAF-RE build with per-icon scaling. |
| <img src="mods/Microchip-Offline-Chat/icon.png" width="56" alt=""> | microchipOfflineChatTranslation | `Microchip-Offline-Chat` | Compatible engine plus separately installed translator and language packs |
| <img src="mods/Microchip-Enemy-Unit-Alert/icon.png" width="56" alt=""> | microchipEnemyUnitAlert | `Microchip-Enemy-Unit-Alert` | Toggle alerts for selected enemies in shared team vision and choose map markers, F7 pings or allied chat in UI Mods Options. Unranked games only. Enable this simulation mod in the lobby. |
| <img src="mods/Microchip-Team-Colour-Bands/icon.png" width="56" alt=""> | microchipTeamColourBands | `Microchip-Team-Colour-Bands` | Display-only team colours |

## Install or update

1. Close the game and download the ZIP for the mod you want from Releases.
2. Extract into `Documents/My Games/Gas Powered Games/Supreme Commander Forged Alliance/mods`.
3. Preserve the installation folder name exactly. Do not append a version or leave an extra wrapper folder.
4. Replace the previous copy when updating, avoiding duplicate mod UIDs. Enable UI mods in FAF's UI Mod Manager. For Eco Sharing and Enemy Unit Alert, the host selects the simulation mod in the unranked game lobby.

Each release includes its requirements, installation notes and SHA-256 checksum.
Game executables and offline translation models are not bundled.

## Engine source

Engine updates remain separate in
[the Microchip x64 engine branch](https://github.com/comsci20-lab/faf-re/tree/codex/microchip-x64-engine).
Installing a UI mod alone does not add engine APIs. See each mod's README/mod_info.lua for details.

## Releases and testing

[Release instructions](tools/mod-release/README.md): update a mod's own version,
then push its matching tag. GitHub publishes only that mod. Branch pushes check
packaging without creating releases. Existing published versions are not overwritten.

```sh
python -m unittest discover -s tools/mod-release -p 'test_*.py' -v
python tools/mod-release/package.py --all --output out/mod-release-check
```

Lua unit checks under `tests/mods` require Python's `lupa` package. Native engine
integration tests remain in the engine repository. Original icon credits include
Caliber, BlackYps and Balthazar; preserve the attribution in the Icon Mod.

Initial source snapshot: `comsci20-lab/faf-re` mods branch at
`f3266c91bc7f36f8f02cee420f4983847724c640`. Mod releases are now published here; engine work remains in the faf-re fork.
