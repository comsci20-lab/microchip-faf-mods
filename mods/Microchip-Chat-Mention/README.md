# Microchip chat toaster

### Voice commands

Use a Windows FAF RE build with `MicrochipDictation`. Run `python tools/chat-voice/install.py` from the client repository with 64-bit Python 3.12. It installs a private Whisper.cpp environment and the English Base model under `%LOCALAPPDATA%/Microchip/faf-voice`. Copying the Lua mod alone does not install recognition.

In a live game press **Ctrl+Shift+M → Commands** and try **Test mic**. Keep the input ID blank for the Windows default, or enter a numeric input ID printed by the installer. Enable commands and save. The first use asks for microphone permission. Recognition runs locally, keeps audio in memory and stops on loss of game focus. Other UI mods can read the resulting text. Wake mode listens for speech throughout focused play. Push to talk and popup mode only open the microphone for dictation.

- Hold Mouse 4 until you finish speaking, or click **Voice reply** under a message and pause to finish. Wait for the listening panel before speaking. Choose a different key if your game already binds Mouse 4.
- Say “Team, need air”, “All chat, good game”, “Message Husky, need mass” or “Reply, on my way”. Reply uses the last incoming channel at recording start. Clicking a popup locks that message. Private replies go to its sender. Add a pronunciation under **Names** if recognition spells a name differently.
- Review the recipient and message. Click **Send** or **Cancel**, or use another push-to-talk command. In wake mode prefix each command with “Commander” or your chosen word. Discarded and expired drafts are never sent. Quick send applies only to clear, explicit ally messages outside wake mode. Reading drafts also forces preview.
- Say “Read last message”, “Read last three messages”, “Repeat”, “Mute chat” or “Unmute chat”. These affect local playback. Incoming speech is configured separately under **Speech**.
- The recogniser can mishear names, numbers and shorthand. Keep quick send off until you have checked your setup. Voice commands are unavailable in replays, while observing and after the game ends.

### Offline speech

Press **Ctrl+Shift+M** and choose **Speech**. Reading is off by default. Turn on **Read incoming messages aloud**, choose all incoming chat, team chat or mentions, and select your engine. Adjust speed, volume and whether to include the sender's name. **Test voice** previews your choices without saving. **Save** applies all settings pages. **Close** discards edits.

- **Kokoro AI** uses Heart by default. With the updated Windows FAF RE engine and [local Kokoro voice helper](https://github.com/comsci20-lab/faf-re/tree/e79d0ff68c5f8b1be87ce9c7f169bd4bf622eedb/tools/kokoro-speech), the picker lists 20 US and 8 UK English voices. Older Kokoro builds offer the original four voices. The first message loads the model. Kokoro reads up to 240 cleaned characters or 20 seconds per message and queues up to three waiting messages.
- **Windows** uses your selected installed Windows voice. It also serves as the fallback if Kokoro is unavailable. Your Windows and Kokoro voice choices are saved separately. Older FAF RE builds with Microchip speech support can still use Windows voices.
- Speech reads incoming chat immediately, even with popups off. Common calls such as `e pls`, `need m`, `t3 air`, `acu under attack` and `strat inc` are spoken in full. The original chat and popup text stay unchanged.
- Replay playback uses the same voice and message filter. Only chat recorded and delivered by FAF can be read. Moving the FAF RE timeline clears queued speech and skips messages during the jump. When signed in to FAF RE, your login identifies your own recorded messages so they stay silent. Offline, all recorded senders are eligible and mentions use your saved nicknames. Resource transfers stay disabled during replays.

### Player voices and pronunciations

Open **Names** and pick a current or saved player, or type their handle. Choose a **Kokoro voice** to read messages from that sender in live games and replays. **Use Speech settings** restores the default. Voice selection works even with sender names turned off. Optionally enter the spelling you want to hear under **Say it like**. For example, try `R4yne` and `Rain`. **Test name** uses the current voice, speed and volume without saving. Use **Add another** to enter multiple names. **Remove** clears the selected mapping. Click **Save** to keep your changes in your profile.

The voice uses these spellings for sender names and whole names within messages. Matching ignores ASCII letter case. Turning off sender names still lets you hear pronunciations within the message. The original text, mention filters and resource recipients stay unchanged.

### Chat popups

UI-only mod for the current FAF ChatController. It watches your actual local player name and optional extra nicknames. Mentions match literal whole names without caring about ASCII case, so `chip` does not match `microchip`. Non-ASCII names match literally; Unicode case folding is not provided.

The sender and original message slide down below the top HUD. Each popup stays for **10 seconds** by default, with a countdown, shrinking timer bar and corner **X**. The timer uses real time, including while the simulation is paused. The first eligible incoming message starts a **five-second window**. Messages from any player within that window appear together in arrival order, with one sound if enabled. A later message starts a new window. Enable **Show all chat messages in popups** to include ordinary chat alongside highlighted mentions.

Ally requests such as **e pls**, **mass**, or **give me energy and mass** appear even with all-chat popups off. Left-click **25%, 50%, 75% or 100%** to offer that fraction of your current store to the sender. Each resource has its own row and can be clicked once per request. FAF limits delivery to the available storage space. Recognition uses chat patterns and can miss unusual phrasing.

Opening uses a 0.36-second slide and fade with a gentle settle. Closing uses a 0.22-second upward slide and fade, for both expiry and the X button. The display timer starts after the entrance, and closing during the entrance continues smoothly from the current position.

Enable the mod in the FAF mod manager. Open **UI Mods Options > Microchip chat toaster** (UI Mod Tools), or press **Ctrl+Shift+M** without UI Mod Tools. Enter comma-separated nicknames and a duration of **1â€“120 seconds**, then Save. Settings persist in your current player profile. Duration changes apply to future mentions. Test Popup previews the draft duration without saving it.

The options also include **Simulation mode**, which generates a local test mention every 10 real seconds while in game, **Play notification sound**, and **Message font size** (12â€“32; default 17). Simulation and sound are off by default. Save to apply changes. Simulation messages never leave your computer; turning off mentions clears queued popups and pauses simulation. The game's incoming-transmission cue (`Interface/UI_Comm_UEF_In`) plays once when each popup opens, including queued and test popups.

Use the font-size **âˆ’ / +** controls or type a size. The sample text updates live, and the step controls immediately preview the new size. **Test Popup** replaces the current popup and clears waiting previews so repeated tests never wait behind old messages. **Save** keeps the chosen size for subsequent mentions. A sound failure cannot hide the popup.

Only incoming player chat accepted by FAF is eligible. Your outgoing chat, including private echoes, stays in the normal chat window. Muted messages, system notifications and camera/location links do not trigger popups. The mod sends no chat. Gifts use the standard FAF resource transfer only on click. It chains the same ChatController hooks as Microchip Offline Chat Translation.

Extract the distributed ZIP into your FAF user `mods` directory, keeping the `Microchip-Chat-Mention` folder intact. Restart the game after enabling the mod. The GIF is an illustrative mockup, not captured gameplay.
