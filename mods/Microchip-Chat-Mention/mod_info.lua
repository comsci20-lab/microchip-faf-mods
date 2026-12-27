name = 'microchipChatToaster'
uid = '735e3254-ea09-47af-9340-4b98ff696f41'
version = 24
description = [[
Hear incoming chat, dictate replies in live games and send resources from popups. Optional voice commands require the updated Windows FAF RE client and local Whisper helper. Optional speech runs offline with a compatible Windows FAF RE build. Kokoro AI also needs the local voice helper. Optional outgoing speech requires DJ Discord Mic and VB-CABLE.

Features
- Optionally hear your outgoing Discord speech on your default speakers or headphones at the same time.
- Speak your own typed public and team messages through DJ Discord Mic. Private messages and replay chat are excluded.
- Dictate team, public or private chat by push to talk, wake word or a popup reply. No voice sending in replays or while observing.
- Review the transcript and recipient, cancel, or send. Only clear, explicit ally messages can optionally skip preview.
- Ask to read recent chat, repeat a line, mute or unmute speech. Recognise FAF shorthand and saved player pronunciations.
- Choose all incoming chat or focus on mentions and ally requests.
- Read all incoming chat, team chat or mentions aloud, even with popups off.
- Hear recorded player chat during replay playback. Skip speech while seeking on the FAF RE timeline.
- Choose from 20 US and 8 UK English Kokoro voices with the updated engine and helper. Use an installed Windows voice directly or as a fallback.
- Assign a Kokoro voice to individual players in live games and replays, with or without a pronunciation.
- Select a current or saved player, or type a name. Preview, save and remove custom pronunciations for senders and names in messages.
- Hear common FAF shorthand as full words. Chat and popup text stay unchanged.
- Hear the sender's name on the first message and whenever someone else speaks.
- Set volume and speed, turn names on or off and test the voice before saving.
- Recognise your name and custom nicknames. Ignore your own messages when your name is known.
- Group messages received within five seconds into one popup.
- Keep up to 20 messages per popup and five waiting popups. During bursts, favour mentions and resource requests. A count shows how many messages stayed in regular chat only.
- Read messages when their popup page opens. Messages older than 35 seconds still appear without being read aloud. Skipped popups stay silent.
- Read speech-only messages immediately. Revisiting a popup page does not repeat its speech.
- Recognise mass and energy requests, including shorthand like 'e pls'.
- Send 25%, 50%, 75% or 100% of your stored resource to the sender with one click.
- Choose each resource once per request to prevent duplicate transfers.
- Adjust text size, display time and sound. A countdown shows when the popup closes.
- Preview popups or run a local test every ten seconds.
- Save changes or close without saving from any settings page.

Configuration
Start DJ Discord Mic and select CABLE Output in Discord. Press Ctrl+Shift+M, open Speech, tick Speak my public and team chat through DJ Discord Mic and Save. For local playback also tick Hear my Discord speech on this PC. Both options are off by default. Everyone in your voice channel may hear team chat.
Press Ctrl+Shift+M and open Commands. Install tools/chat-voice/install.py from the client repository with Python 3.12. Voice commands are off by default. Hold Mouse 4 or choose another key. Say Team, Reply, All chat or Message followed by a player name and your message. In wake mode start each command with Commander. Click Send or Cancel to review. Microphone testing never sends. Wake mode listens while the live game has focus.
Open UI Mods Options with UI Mod Tools or press Ctrl+Shift+M. Under Speech, enable reading and choose a voice. Speech is off by default. Kokoro starts with Heart. Under Names, choose a player and a Kokoro voice. Say it like is optional. Click Test name to preview. Choose Use Speech settings to restore the default voice. Save applies all pages to your profile. Close discards edits. Requires the current FAF ChatController. Windows speech needs an installed voice and Microchip speech support in FAF RE.

Mod Type
UI only. Other players do not need to install this mod.]]
author = 'Microchip'
ui_only = true
exclusive = false
selectable = true
enabled = true
__umt = true
icon = '/mods/Microchip-Chat-Mention/icon.png'
