from pathlib import Path
import unittest

from lupa.lua51 import LuaRuntime


MOD = Path(__file__).resolve().parents[2] / 'mods' / 'Microchip-Chat-Mention'


class PopupDeliveryTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime()
        self.g = self.lua.globals()
        self.lua.execute("""
            now = 0
            batches, history = {}, {}
            spoken = {}
            function MicrochipSpeak(...) table.insert(spoken, {...}); return true end
            function MicrochipStopSpeech() stopped = true end
            config = {showAll = true}
            clients = {{name = 'Me', ['local'] = true}, {name = 'Scout'}}
            armies = {{nickname = 'Me'}, {nickname = 'Scout'}, {nickname = 'Ally'}}
            gifts = {}
            function SimCallback(action) table.insert(gifts, action) end
            function SessionIsReplay() return replay end
            function SessionIsGameOver() return over end
            function IsObserver() return observer end
            function IsAlly(a,b) return b ~= enemy end
            function GetFocusArmy() return focus or 1 end
            function GetArmiesTable() return {armiesTable = armies} end
            function GetSessionClients() return clients end
            function GetSystemTimeSeconds() return now end
            function GetFrame() return {} end
            function IsDestroyed() return false end
            function IsValidEntry(entry) return entry.Type == 'Chat' end
            function AppendEntry(entry) table.insert(history, entry) end
            sent, mic = {}, {}
            function SessionSendChatMessage(a,b) table.insert(sent,b or a) end
            function MicrochipDiscordMic(text) table.insert(mic,text); return true end
            function Send(text) SessionSendChatMessage({Chat=true, to='all', text=text}) end
            function SendThroughSim(message) message.Id = 'my-sim-id' end
            function OnReceive(sender, message)
                if not message.muted then
                    AppendEntry({ArmyID = message.army, Text = message.text,
                                 Type = 'Chat', Recipient = message.to, Id = message.Id})
                end
            end
            function makeTimer()
                local coord = {Set = function() end}
                timer = {Left=coord, Top=coord, Width=coord, Height=coord,
                         DisableHitTest=function() end, SetNeedsFrameUpdate=function(self,on) self.running=on end}
                return timer
            end
            mods = {
                ['/lua/user/prefs.lua'] = {
                    GetFromCurrentProfile=function() return config end,
                    SetToCurrentProfile=function(_, value) config=value end
                },
                ['/lua/maui/group.lua'] = {Group=makeTimer},
                ['/mods/Microchip-Chat-Mention/modules/popup.lua'] = {
                    PushBatch = function(messages, count) omitted=count; table.insert(batches, messages) end,
                    Push = function(message) table.insert(batches, {message}) end,
                    Clear = function() batches = {} end
                },
            }
            function import(path) return assert(mods[path], path) end
            function loadMod(source, path)
                local env = setmetatable({}, {__index=_G})
                setfenv(assert(loadstring(source)), env)()
                mods[path] = env
                return env
            end
        """)
        for module in ('matching', 'requests', 'mentions'):
            rel = f'modules/{module}.lua'
            self.mentions = self.g.loadMod((MOD / rel).read_text(), f'/mods/Microchip-Chat-Mention/{rel}')
        self.lua.execute((MOD / 'hook/lua/ui/game/chat/ChatController.lua').read_text())
        self.mentions.Start()

    def receive(self, when, sender, text, army=2, **kwargs):
        self.g.now = when
        kwargs.setdefault('to', 'all')
        self.g.OnReceive(sender, self.lua.table_from(dict(text=text, army=army, **kwargs)))

    def test_discord_mic_only_for_opted_in_typed_live_chat(self):
        self.lua.execute('''
            Send('default off')
            local mention = import('/mods/Microchip-Chat-Mention/modules/mentions.lua')
            mention.Settings().discordMic = true
            Send('public')
            mention.Settings().discordMonitor = true
            SessionSendChatMessage({}, {Chat=true, to='allies', text='team'})
            SessionSendChatMessage({}, {Chat=true, to=2, text='secret'})
            Send('/command')
            SendDictated('dictated')
            replay = true
            Send('replay')
            replay, observer = false, true
            Send('observer')
            observer = false
            mention.Settings().discordMic = false
            Send('disabled')
            assert(#sent == 9 and #mic == 2 and mic[1] == 'public' and mic[2] == string.char(1)..'DJM'..string.char(1)..'team')
            assert(sent[3].text == 'team')
        ''')

    def frame(self, when):
        self.g.now = when
        self.g.timer.OnFrame(self.g.timer, 0.016)

    def display(self, index):
        for message in self.g.batches[index].values():
            if message.onDisplay:
                message.onDisplay()

    def setup_commands(self):
        self.lua.execute("""
            sent, channel = {}, 'all'
            function MicrochipDictation(command)
                if command == 'poll' then return event end
                return 'loading'
            end
            function pulse(value)
                now, event = now + 0.2, value
                timer.OnFrame()
            end
            mods['/mods/Microchip-Chat-Mention/modules/popup.lua'].VoicePanel = function(title, body, label, ok, cancel)
                panel = {title=title, body=body, ok=ok, cancel=cancel}
            end
            mods['/lua/ui/game/chat/ChatModel.lua'] = {GetSingleton=function()
                return {Recipient=function() return channel end}
            end}
            mods['/lua/ui/game/chat/ChatController.lua'] = {
                SetRecipient=function(id) channel=id end,
                Send=function(text) table.insert(sent, {channel,text}) end
            }
        """)
        for module in ('commands', 'voice'):
            rel = f'modules/{module}.lua'
            self.g.loadMod((MOD / rel).read_text(), f'/mods/Microchip-Chat-Mention/{rel}')
        self.mentions.Save(self.lua.table(commands=True, quickSend=True, enabled=False))
        self.g.pulse('ready')

    def test_voice_locks_private_reply_and_restores_chat(self):
        self.setup_commands()
        self.lua.execute("""
            OnReceive('Scout',{army=2,text='Need mass',to=1})
            pulse('begin')
            OnReceive('Ally',{army=3,text='Need energy',to='all'})
            pulse('final Reply, sending now.')
            assert(not sent[1] and panel.title == 'Review  /  PRIVATE  /  Scout')
            panel.ok()
            assert(sent[1][1]==2 and sent[1][2]=='sending now.' and channel=='all')
            pulse('begin')
            pulse('final Reply, hello.')
            assert(panel.title=='Review  /  ALL CHAT')
            panel.cancel()
            assert(not sent[2])
        """)

    def test_voice_confirmations_and_guards(self):
        self.setup_commands()
        self.lua.execute("""
            pulse('begin')
            pulse('review Team, build tech three anti air.')
            assert(not sent[1] and panel.body=='build T3 AA.')
            pulse('begin')
            pulse('final Send.')
            assert(sent[1][1]=='allies' and channel=='all')
            pulse('begin')
            pulse('final Team, hold.')
            assert(sent[2][1]=='allies')
            pulse('begin')
            pulse('final Message Scout, hello.')
            armies[2].nickname = 'Other'
            panel.ok()
            pulse('begin')
            pulse('final Team, /quit')
            pulse('begin')
            pulse('final Message Unknown, hello.')
            assert(not sent[3] and not panel.ok)
            pulse('begin')
            replay = true
            pulse('final Team, stop.')
            assert(not sent[3])
        """)

    def test_voice_names_history_and_ambiguity(self):
        self.setup_commands()
        self.lua.execute("""
            local m = mods['/mods/Microchip-Chat-Mention/modules/mentions.lua']
            m.Save({commands=true, enabled=false, speech=true, pronunciations={{name='Scout',say='Ranger'}}})
            pulse('ready')
            pulse('begin')
            pulse('final Message Ranger, move.')
            assert(panel.title=='Review  /  PRIVATE  /  Scout')
            panel.cancel()
            armies[3].nickname='Ranger'
            pulse('begin')
            pulse('final Message Ranger, move.')
            assert(not panel.ok and not sent[1])
            OnReceive('Scout',{army=2,text='Hello',to='allies'})
            pulse('begin')
            pulse('final Mute chat.')
            local count = table.getn(spoken)
            OnReceive('Ranger',{army=3,text='Test',to='allies'})
            assert(table.getn(spoken)==count)
            pulse('begin')
            pulse('final Read last three messages.')
            assert(spoken[count+1][1]=='Scout says, Hello. Ranger says, Test')
            pulse('begin')
            pulse('final Unmute chat.')
            pulse('begin')
            pulse('final All chat, good game.')
            assert(panel.title=='Review  /  ALL CHAT')
            now = now + 30
            pulse('final Send.')
            assert(not sent[1] and not panel.ok)
        """)

    def test_voice_popup_and_mic_test_never_change_target(self):
        self.setup_commands()
        self.lua.execute("""
            local v = mods['/mods/Microchip-Chat-Mention/modules/voice.lua']
            v.Reply(v.Receive('Scout', {to=1,text='test'}, 2))
            pulse('begin')
            pulse('final Team, hi')
            assert(panel.title=='Review  /  PRIVATE  /  Scout')
            pulse('blur')
            assert(not panel.ok)
            mods['/mods/Microchip-Chat-Mention/modules/mentions.lua'].TestMic(config)
            pulse('ready')
            pulse('begin')
            pulse('final Team, testing')
            assert(not sent[1])
        """)

    def test_speech_waits_for_display_even_after_batch_is_queued(self):
        self.mentions.Save(self.lua.table_from(dict(speech=True, showAll=True, speakNames=False)))
        self.receive(0, 'Scout', 'first')
        self.receive(3, 'Ally', 'second')
        self.frame(5)
        self.receive(6, 'Scout', 'third')
        self.frame(11)
        self.assertEqual(len(self.g.spoken), 0)
        self.display(1)
        self.assertEqual([v[1] for v in self.g.spoken.values()], ['first', 'second'])
        self.display(2)
        self.assertEqual(self.g.spoken[3][1], 'third')

    def mock_popup(self):
        self.lua.execute("""
            local function noop() end
            local edge = setmetatable({Set=noop}, {__call=function() return 10 end})
            drawn, fades, writes = {}, 0, 0
            local function control()
                return setmetatable({Width=edge, Height=edge, Depth=edge, Top=edge,
                    SetText=function() writes=writes+1 end, SetAlpha=function() fades=fades+1 end},
                    {__index=function() return noop end})
            end
            function GetFrame()
                return {Width=function() return 800 end, Height=function() return 200 end,
                    Top=function() return 0 end, GetTopmostDepth=function() return 10 end}
            end
            mods['/lua/ui/uiutil.lua'] = {CreateText=function(parent, text)
                table.insert(drawn, text)
                if text:find('1 / 2') then pager = parent end
                return control()
            end}
            mods['/lua/maui/layouthelpers.lua'] = {ScaleNumber=function(n) return n end,
                AtCenterIn=noop, AtLeftTopIn=noop, AtHorizontalCenterIn=noop}
            mods['/lua/maui/group.lua'] = {Group=function() panel=control() return panel end}
            mods['/lua/maui/bitmap.lua'] = {Bitmap=control}
            mods['/lua/maui/text.lua'] = {WrapText=function(text) return {text} end}
            function WARN(message) error(message) end
        """)
        self.g.loadMod((MOD / 'modules/popup.lua').read_text(), '/mods/Microchip-Chat-Mention/modules/popup.lua')

    def test_popup_reads_each_page_once_and_waits_for_previous_panel(self):
        self.mock_popup()
        self.mentions.Save(self.lua.table_from(dict(speech=True, showAll=True, speakNames=False, sound=False, seconds=20)))
        self.receive(0, 'Scout', 'first')
        self.receive(1, 'Ally', 'second')
        self.frame(5)
        self.assertEqual([v[1] for v in self.g.spoken.values()], ['first'])
        self.receive(6, 'Scout', 'third')
        self.frame(11)
        self.lua.execute("for i=1,2 do pager:HandleEvent({Type='ButtonPress'}) end")
        self.assertEqual([v[1] for v in self.g.spoken.values()], ['first', 'second'])
        self.lua.execute("now=32 panel:OnFrame() now=33 panel:OnFrame()")
        self.assertEqual([v[1] for v in self.g.spoken.values()], ['first', 'second', 'third'])

    def test_show_all_overflow_preserves_requests_mentions_and_text_order(self):
        self.mock_popup()
        self.mentions.Save(self.lua.table_from(dict(speech=True, showAll=True, speakNames=False, seconds=120)))
        lines = ['intro', 'Me help', 'ordinary one', 'need mass', 'ordinary two', 'third', 'fourth', 'fifth']
        for i, text in enumerate(lines):
            self.receive(6 * i, 'Scout', text)
            self.frame(6 * i + 5)
        self.assertEqual(len(self.g.history), len(lines))
        self.assertEqual(len(self.g.spoken), 1)
        self.lua.execute('for i=1,6 do now=now+121 panel:OnFrame() now=now+1 panel:OnFrame() end')
        self.assertIn('Scout  (+2 in chat)', list(self.g.drawn.values()))
        self.assertEqual([text for text in self.g.drawn.values() if text in lines],
                         ['intro', 'Me help', 'need mass', 'third', 'fourth', 'fifth'])
        self.assertEqual([line[1] for line in self.g.spoken.values()], ['intro'])

    def test_ordinary_message_cannot_evict_a_full_queue_of_mentions(self):
        self.mock_popup()
        self.mentions.Save(self.lua.table_from(dict(speech=True, showAll=True, speakNames=False, seconds=120)))
        for i in range(6):
            self.receive(6 * i, 'Scout', 'Me help ' + str(i))
            self.frame(6 * i + 5)
        self.receive(36, 'Scout', 'ordinary')
        self.frame(41)
        self.lua.execute('for i=1,6 do now=now+121 panel:OnFrame() now=now+1 panel:OnFrame() end')
        self.assertIn('Scout  (+1 in chat)', list(self.g.drawn.values()))
        self.assertEqual([text for text in self.g.drawn.values() if text.startswith('Me help') or text == 'ordinary'],
                         ['Me help ' + str(i) for i in range(6)])
        self.assertEqual([line[1] for line in self.g.spoken.values()], ['Me help 0'])

    def test_popup_speech_age_is_checked_for_each_line_at_display(self):
        self.mentions.Save(self.lua.table_from(dict(speech=True, showAll=True)))
        self.receive(1, 'Scout', 'too old')
        self.receive(2, 'Scout', 'at limit')
        self.receive(3, 'Scout', 'new')
        self.frame(6)
        self.assertEqual(len(self.g.spoken), 0)
        self.g.now = 37
        self.display(1)
        self.assertEqual([line[1] for line in self.g.spoken.values()], ['Scout says, at limit', 'new'])
        self.assertEqual([line.text for line in self.g.batches[1].values()], ['too old', 'at limit', 'new'])

    def test_single_burst_is_bounded_and_keeps_priority_messages(self):
        self.receive(0, 'Scout', 'Me help')
        self.receive(0, 'Scout', 'need mass')
        for i in range(40):
            self.receive(1, 'Scout', 'ordinary ' + str(i))
        self.frame(5)
        self.assertEqual(len(self.g.history), 42)
        self.assertEqual(self.g.omitted, 22)
        self.assertEqual([item.text for item in self.g.batches[1].values()],
                         ['Me help', 'need mass'] + ['ordinary ' + str(i) for i in range(22, 40)])

    def test_timer_and_animation_only_run_when_needed(self):
        self.mock_popup()
        self.assertFalse(self.g.timer.running)
        self.receive(0, 'Scout', 'hello')
        self.assertTrue(self.g.timer.running)
        self.frame(5)
        self.assertFalse(self.g.timer.running)
        self.lua.execute('now=5.5 panel:OnFrame()')
        writes, fades = self.g.writes, self.g.fades
        self.lua.execute('now=5.8 panel:OnFrame()')
        self.assertEqual((self.g.writes, self.g.fades), (writes, fades))
        self.lua.execute('now=6.5 panel:OnFrame()')
        self.assertEqual((self.g.writes, self.g.fades), (writes + 1, fades))
        self.mentions.Save(self.lua.table_from(dict(simulation=True)))
        self.assertTrue(self.g.timer.running)
        self.mentions.Save(self.lua.table_from(dict(enabled=False)))
        self.assertFalse(self.g.timer.running)
        self.g.replay = True
        self.mentions.Save(self.lua.table_from(dict(enabled=False, speech=True)))
        self.assertTrue(self.g.timer.running)

    def test_seek_cancels_speech_for_waiting_popup(self):
        self.g.replay = True
        self.mentions.Save(self.lua.table_from(dict(speech=True, showAll=True)))
        self.receive(0, 'Scout', 'before')
        self.lua.execute('function ReplaySeekProgress() return progress end progress = {}')
        self.frame(1)
        self.g.progress = None
        self.frame(5)
        self.display(1)
        self.assertEqual(len(self.g.spoken), 0)

    def messages(self):
        return [[(m.sender, m.text, bool(m.matched)) for m in group.values()]
                for group in self.g.batches.values()]

    def mock_settings(self):
        self.lua.execute("""
            local function noop() end
            local controls, edits
            function MicrochipSpeechVoices() return {'Test voice'} end
            local function control(parent)
                local size = {Set=noop}
                local c = {parent=parent, depth=parent.depth+1, Width=size, Height=size,
                           SetColor=noop, SetSolidColor=noop}
                function c:DisableHitTest() self.passive=true end
                function c:Hide() self.hidden=true end
                function c:Show() self.hidden=false end
                function c:SetText(text) self.text=text end
                function c:GetText() return self.text end
                function c:ClearItems() self.items={} end
                function c:AddItems(items, i)
                    if not self.index then table.insert(choices, self) end
                    self.items,self.index=items,i
                end
                function c:select(i)
                    self.index=i
                    self:OnClick(i,self.items[i])
                end
                function c:GetItem() return self.index end
                function c:SetValue(n) self.value=n end
                function c:GetValue() return self.value end
                table.insert(controls, c)
                return c
            end
            mods['/lua/maui/group.lua'] = {Group=control}
            mods['/lua/maui/bitmap.lua'] = {Bitmap=control}
            mods['/lua/maui/edit.lua'] = {Edit=function(parent)
                local c=control(parent); table.insert(edits, c); return c
            end}
            mods['/lua/ui/controls/combo.lua'] = {Combo=control}
            mods['/lua/maui/slider.lua'] = {IntegerSlider=control}
            mods['/lua/maui/layouthelpers.lua'] = {
                ScaleNumber=function(n) return n end, AtLeftTopIn=noop, AtCenterIn=noop,
                FillParent=function(c) c.full=true end
            }
            mods['/lua/ui/uiutil.lua'] = {
                CreateText=control, SetupEditStd=noop,
                CreateButtonWithDropshadow=function(parent, path, label)
                    local c=control(parent); c.label=label; return c
                end
            }
            mods['/lua/ui/controls/popups/popup.lua'] = {Popup=function()
                return {OnClosed=noop, Close=function(self) self:OnClosed(); self.closed=true end}
            end}
            function openSettings()
                controls, edits, choices = {}, {}, {}
                dialog = Open({depth=0})
                dialog.edits = edits
                return edits[2]
            end
            function click(label)
                -- Maui keeps the first hit on a depth tie. Full-page groups cover every button.
                local hit
                for _, c in ipairs(controls) do
                    if (c.full or c.label==label) and not c.passive and not c.hidden and
                       not c.parent.hidden and (not hit or c.depth>hit.depth) then hit=c end
                end
                assert(hit and hit.label==label, label .. ' intercepted')
                hit:OnClick()
            end
        """)
        self.lua.execute((MOD / 'modules/options.lua').read_text())

    def test_settings_footer_on_all_pages(self):
        self.mock_settings()
        for page, seconds in [('Popups', 18), ('Speech', 24), ('Names', 30), ('Commands', 33)]:
            for action in ('Save', 'Close'):
                with self.subTest(page=page, action=action):
                    self.g.openSettings().text = str(seconds if action == 'Save' else 31)
                    if page != 'Popups':
                        self.g.click(page)
                    elif action == 'Close':
                        self.g.click('Speech')
                        self.g.click('Popups')
                    self.g.click(action)
                    self.assertTrue(self.g.dialog.closed)
                    self.assertEqual(self.g.config.seconds, seconds)

    def mock_kokoro(self):
        self.lua.execute("""
            kokoro = {}
            function MicrochipKokoroAvailable() return not unavailable end
            function MicrochipKokoroSpeak(...) table.insert(kokoro, {...}); return not busy end
        """)

    def test_voice_preview_and_separate_engine_preferences(self):
        self.mock_kokoro()
        self.mock_settings()
        self.lua.execute("""
            openSettings()
            click('Speech')
            choices[3].index, choices[4].index = 2, 2
            click('Test voice')
            click('Close')
        """)
        self.assertEqual(self.g.kokoro[1][2], 'bf_emma')
        self.assertEqual(self.g.kokoro[1][5], 1)
        self.assertEqual(self.mentions.Settings().kokoroVoice, 'af_heart')
        self.lua.execute("""
            openSettings()
            click('Speech')
            choices[2].index, choices[3].index, choices[4].index = 2, 4, 2
            click('Test voice')
            click('Save')
            openSettings()
            click('Speech')
            assert(choices[2].index == 2 and choices[3].index == 4 and choices[4].index == 2)
        """)
        self.assertEqual(self.g.spoken[1][2], 1)
        self.assertEqual(self.g.config.speechEngine, 'windows')
        self.assertEqual(self.g.config.kokoroVoice, 'am_michael')
        self.assertFalse(self.g.config.speech)

    def test_kokoro_and_windows_fallback(self):
        self.mock_kokoro()
        self.receive(0, 'Ally', 'quiet')
        self.assertEqual(len(self.g.kokoro), 0)
        self.mentions.Save(self.lua.table_from(dict(speech=True, enabled=False, voice=2, rate=-2, volume=55)))
        self.receive(1, 'Ally', 'need m')
        self.assertEqual(list(self.g.kokoro[1].values()), ['Ally says, need mass', 'af_heart', 55, -2, 2])
        self.g.busy = True
        self.receive(2, 'Scout', 'busy')
        self.assertEqual(len(self.g.spoken), 0)
        self.g.unavailable = True
        self.receive(3, 'Ally', 'e pls')
        self.assertEqual(list(self.g.spoken[1].values()), ['energy please', 2, 55, -2])
        self.g.unavailable = self.g.busy = False
        self.mentions.Save(self.lua.table_from(dict(speech=True, speechEngine='windows', voice=1)))
        self.receive(4, 'Ally', 'selected')
        self.assertEqual(self.g.spoken[2][2], 1)
        self.assertEqual(len(self.g.kokoro), 2)

    def test_player_voice_without_pronunciation_and_reset(self):
        self.mock_kokoro()
        self.mock_settings()
        self.lua.execute("""
            armies[2].human=true
            openSettings()
            click('Names')
            choices[5]:select(2)
            assert(choices[6].items[1]=='Use Speech settings')
            choices[6].index=3
            click('Test name')
            assert(kokoro[1][2]=='bf_emma')
            click('Save')
            assert(config.pronunciations.scout.kokoroVoice=='bf_emma' and not config.pronunciations.scout.say)
            openSettings()
            click('Names')
            choices[5]:select(2)
            assert(choices[6].index==3 and dialog.edits[5].text=='')
            choices[6].index=1
            click('Save')
            assert(not config.pronunciations.scout)
        """)

    def test_player_voice_is_selected_by_sender_including_replays(self):
        self.mock_kokoro()
        self.lua.execute("""
            config.enabled=false
            config.speech=true
            config.pronunciations={{name='Scout',kokoroVoice='bf_emma'},{name='Ally',say='Al',kokoroVoice='am_michael'}}
            mods['/mods/Microchip-Chat-Mention/modules/mentions.lua'].Save(config)
        """)
        self.receive(1, 'Scout', 'Hello Ally')
        self.receive(2, 'SCOUT', 'Another message')
        self.receive(3, 'Someone', 'Scout')
        self.g.replay = True
        self.mentions.Settings().speakNames = False
        self.receive(4, 'Ally', 'Hi Scout')
        self.assertEqual([(r[1],r[2]) for r in self.g.kokoro.values()], [
            ('Scout says, Hello Al','bf_emma'), ('Another message','bf_emma'),
            ('Someone says, Scout','af_heart'), ('Hi Scout','am_michael')])
        self.g.unavailable = True
        self.receive(5, 'Scout', 'Fallback')
        self.assertEqual(self.g.spoken[1][1], 'Fallback')

    def test_names_preview_apply_remove_and_cancel(self):
        self.mock_kokoro()
        self.mock_settings()
        self.lua.execute("""
            armies[2].human = true
            armies[3].human, armies[3].civilian = true, true
            openSettings()
            click('Names')
            assert(#choices[5].items==2 and choices[5].items[2]=='Scout')
            choices[5]:select(2)
            assert(dialog.edits[4].text=='Scout')
            click('Save')
            assert(not dialog.closed)
            dialog.edits[5].text='Sky'
            click('Test name')
            click('Add another')
            dialog.edits[4].text, dialog.edits[5].text='  L1C  ', '  Lick  '
            click('Speech')
            click('Save')
            armies[2].human=false
            openSettings()
            click('Names')
            assert(#choices[5].items==3)
            choices[5]:select(2)
            assert(dialog.edits[4].text=='L1C' and dialog.edits[5].text=='Lick')
            dialog.edits[5].text='Leak'
            choices[5]:select(3)
            click('Remove')
            click('Close')
        """)
        self.assertEqual(self.g.kokoro[1][1], 'Sky')
        self.assertEqual(self.g.config.pronunciations.l1c.say, 'Lick')
        self.assertEqual(self.mentions.Settings().pronunciations.scout.say, 'Sky')
        self.lua.execute("""
            openSettings()
            click('Names')
            choices[5]:select(2)
            dialog.edits[5].text='Lease'
            choices[5]:select(3)
            click('Remove')
            click('Save')
        """)
        self.assertEqual(self.g.config.pronunciations.l1c.say, 'Lease')
        self.assertIsNone(self.g.config.pronunciations.scout)

    def test_player_pronunciation_changes_only_speech_in_live_and_replays(self):
        self.lua.execute("""
            config.pronunciations = {
                x={name='Scout', say='Sky'},
                y={name='L1c.x', say='Lick'},
                z={name='Sky', say='Other'},
                w={name='L1c', say='Short'},
            }
            config.speech=true
            config.showAll=true
        """)
        self.mentions.Save(self.g.config)
        self.receive(0, 'Scout', '@L1C.x, e pls')
        self.frame(5)
        self.display(1)
        self.assertEqual(self.g.spoken[1][1], 'Sky says, Lick, energy please')
        self.assertEqual(self.messages(), [[('Scout', '@L1C.x, e pls', False)]])
        self.assertEqual(self.g.batches[1][1].sender, 'Scout')
        self.g.replay = True
        self.receive(8, 'L1c.X', 'Scout, SCOUT_2, scouting, L1cZx gg')
        self.frame(13)
        self.display(2)
        self.assertEqual(self.g.spoken[2][1], 'Lick says, Sky, SCOUT_2, scouting, L1cZx good game')
        self.g.config.speakNames=False
        self.mentions.Save(self.g.config)
        self.receive(14, 'Scout', 'L1c, t3 air')
        self.frame(19)
        self.display(3)
        self.assertEqual(self.g.spoken[3][1], 'Short, tech three air')

    def test_voice_list_uses_engine_keys_and_keeps_saved_choice(self):
        self.lua.execute("""
            function MicrochipKokoroVoices()
                return {'af_heart','bf_emma','af_bella','am_michael','bm_lewis'}
            end
        """)
        matching = self.g.loadMod((MOD / 'modules/matching.lua').read_text(), 'voice-picker')
        self.assertEqual(matching.KokoroVoices[5].name, 'Lewis (UK, male)')
        self.assertEqual(matching.Normalize(self.lua.table_from(dict(kokoroVoice='bm_lewis'))).kokoroVoice, 'bm_lewis')
        self.assertEqual(matching.Normalize(self.lua.table_from(dict(kokoroVoice='unknown'))).kokoroVoice, 'af_heart')

    def test_shorthand_changes_speech_only(self):
        self.mentions.Save(self.lua.table_from(dict(speech=True, showAll=True, speakNames=False)))
        lines = [('e pls', 'energy please'), ('need m', 'need mass'), ('T3 air', 'tech three air'),
                 ('ACU under attack!', 'commander under attack!'), ('strat inc', 'strategic bomber incoming'),
                 ('gg', 'good game'), ("I'm GG_Player, not strategy", "I'm GG_Player, not strategy")]
        for index, (text, _) in enumerate(lines):
            self.receive(index / 10, 'Scout', text)
        self.frame(6)
        self.display(1)
        self.assertEqual([call[1] for call in self.g.spoken.values()], [spoken for _, spoken in lines])
        self.assertEqual([m.text for m in self.g.batches[1].values()], [text for text, _ in lines])

    def test_groups_in_order_and_keeps_mentions_red(self):
        self.receive(1, 'Scout', 'first')
        self.receive(5.9, 'Ally', 'Me, help', army=3)
        self.frame(5.99)
        self.assertEqual(self.messages(), [])
        self.frame(6)
        self.assertEqual(self.messages(), [[('Scout', 'first', False), ('Ally', 'Me, help', True)]])
        self.receive(6.1, 'Scout', 'next')
        self.frame(11.09)
        self.assertEqual(len(self.messages()), 1)
        self.frame(11.1)
        self.assertEqual(self.messages()[1], [('Scout', 'next', False)])

    def test_late_frame_keeps_distinct_windows(self):
        self.receive(1, 'Scout', 'one')
        self.receive(7, 'Scout', 'two')
        self.frame(7.1)
        self.assertEqual(self.messages(), [[('Scout', 'one', False)]])
        self.frame(12)
        self.assertEqual(self.messages()[1], [('Scout', 'two', False)])

    def test_own_echo_and_self_receive_remain_in_regular_chat_only(self):
        self.mentions.Save(self.lua.table_from({'speech': True, 'showAll': True}))
        self.lua.execute("AppendEntry{ArmyID=1, Text='Me echo', Type='Chat', Recipient='all'}")
        self.receive(1, 'Me', 'Me outgoing', army=1)
        self.receive(2, 'ME', 'team', army=1, to='allies')
        self.receive(3, 'me', 'private', army=1, to=2)
        self.receive(4, 'Me', 'observer', army=-1, Observer=True)
        self.assertEqual(len(self.g.spoken), 0)
        self.frame(7)
        self.assertEqual(self.messages(), [])
        self.assertEqual(len(self.g.history), 5)

    def test_locally_sent_id_returning_under_an_alias_stays_out_of_popups(self):
        self.mentions.Save(self.lua.table_from({'speech': True, 'showAll': True}))
        self.lua.execute("""
            local message = {text = 'outgoing through sim', army = 1, to = 'all'}
            SendThroughSim(message)
            OnReceive('AnotherArmyNickname', message)
            clients = {}
            OnReceive('AnotherArmyNickname', message)
        """)
        self.assertEqual(len(self.g.spoken), 0)
        self.receive(1, 'Scout', 'still visible', Id='different')
        self.frame(6)
        self.assertEqual(len(self.g.history), 3)
        self.assertEqual(self.messages(), [[('Scout', 'still visible', False)]])

    def test_incoming_speech_is_opt_in_immediate_and_independent(self):
        self.receive(0, 'Ally', 'quiet by default')
        self.assertEqual(len(self.g.spoken), 0)
        self.mentions.Save(self.lua.table_from(dict(enabled=False, speech=True, voice=2, rate=-3, volume=65)))
        self.g.focus = 2
        self.g.observer = True
        self.receive(1, 'Scout', 'hello', Id='msg')
        self.receive(1.1, 'Scout', 'hello')
        self.receive(1.2, 'Scout', 'hello', Id='msg')
        self.receive(1.3, 'Scout', 'muted', muted=True)
        self.receive(1.4, 'Scout', 'notice', to='notify')
        self.g.clients = self.lua.table()
        self.receive(3, 'Alias', 'unknown local client')
        self.assertEqual(len(self.g.spoken), 1)
        self.assertEqual(list(self.g.spoken[1].values()), ['Scout says, hello', 2, 65, -3])
        self.frame(8)
        self.assertEqual(self.messages(), [])

    def test_names_follow_spoken_order_including_delayed_popups(self):
        self.mentions.Save(self.lua.table_from(dict(speech=True, showAll=False)))
        self.receive(1, 'Scout', 'hello')
        self.receive(2, 'Ally', 'Me, look north')
        self.receive(3, 'Me', 'ignored')
        self.receive(4, 'SCOUT', 'still here')
        self.receive(5, 'Ally', 'Me, look south')
        self.frame(8)
        self.display(1)
        self.receive(9, 'Scout', 'ready')
        self.assertEqual([line[1] for line in self.g.spoken.values()], [
            'Scout says, hello', 'still here', 'Ally says, Me, look north', 'Me, look south', 'Scout says, ready',
        ])

    def test_replay_speaks_recorded_chat_with_no_local_player(self):
        self.mock_kokoro()
        self.g.replay, self.g.observer, self.g.focus = True, True, 2
        self.g.clients = self.lua.table()
        self.receive(0, 'Scout', 'speech is off')
        self.mentions.Save(self.lua.table_from(dict(enabled=False, speech=True)))
        self.receive(1, 'Scout', 'strat inc', Id='one')
        self.receive(1.1, 'Scout', 'strat inc', Id='one')
        self.receive(2, 'Ally', 'muted', muted=True)
        self.receive(3, 'Ally', 'notice', to='notify')
        self.receive(4, 'Ally', 'e pls', to='allies')
        self.frame(10)
        self.assertEqual([line[1] for line in self.g.kokoro.values()],
                         ['Scout says, strategic bomber incoming', 'Ally says, energy please'])
        self.assertEqual(self.messages(), [])
        self.assertEqual(len(self.g.gifts), 0)

    def test_replay_filters_use_viewer_login_and_saved_nicknames(self):
        self.g.replay = True
        self.lua.execute("""
            clients = {{name = 'Local', ['local'] = true}}
            function FafOnline_Status() return {signIn='signedin', login='Me'} end
        """)
        self.mentions.Save(self.lua.table_from(dict(speech=True, speechMode='mentions', nicknames='Blue')))
        self.receive(1, 'Scout', 'Local, help')
        self.receive(2, 'Scout', 'Me, help')
        self.receive(3, 'ME', 'Blue')
        self.g.FafOnline_Status = None
        self.receive(4, 'Ally', 'Blue, help')
        self.frame(7)
        self.display(1)
        self.mentions.Save(self.lua.table_from(dict(speech=True, speechMode='allies', speakNames=False)))
        self.receive(8, 'Scout', 'public')
        self.receive(9, 'Scout', 'gg', to='allies')
        self.assertEqual([line[1] for line in self.g.spoken.values()],
                         ['Scout says, Me, help', 'Ally says, Blue, help', 'good game'])

    def test_replay_seek_stops_speech_once_and_skips_catch_up(self):
        self.g.replay = True
        self.mentions.Save(self.lua.table_from(dict(enabled=False, speech=True)))
        self.lua.execute("""
            stops = 0
            function MicrochipStopSpeech() stops = stops + 1 end
            function ReplaySeekProgress() return progress end
        """)
        self.receive(0, 'Scout', 'before')
        self.g.progress = self.lua.table()
        self.frame(1)
        self.frame(1.1)
        self.assertEqual(self.g.stops, 1)
        self.receive(2, 'Scout', 'skipped')
        self.g.progress = None
        self.receive(3, 'Scout', 'after')
        self.assertEqual(self.g.stops, 1)
        self.assertEqual([line[1] for line in self.g.spoken.values()], ['Scout says, before', 'Scout says, after'])

    def test_speech_filters_and_disable(self):
        self.mentions.Save(self.lua.table_from(dict(speech=True, speechMode='allies', speakNames=False)))
        self.receive(1, 'Scout', 'all')
        self.receive(2, 'Scout', 'help', to='allies')
        self.assertEqual(self.g.spoken[1][1], 'help')
        self.mentions.Save(self.lua.table_from(dict(speech=True, speechMode='mentions', nicknames='Blue')))
        self.receive(8, 'Scout', 'miss')
        self.receive(9, 'Scout', 'Blue, here', to=1)
        self.frame(14)
        self.display(1)
        self.g.stopped = False
        self.mentions.Save(self.lua.table_from({'speech': False}))
        self.assertTrue(self.g.stopped)
        self.receive(15, 'Scout', 'Me again')
        self.assertEqual([v[1] for v in self.g.spoken.values()], ['help', 'Scout says, Blue, here'])

    def test_unsupported_engine_keeps_popups(self):
        self.g.MicrochipSpeak = self.g.MicrochipStopSpeech = None
        self.mentions.Save(self.lua.table_from(dict(speech=True, showAll=True)))
        self.receive(1, 'Scout', 'hello')
        self.frame(6)
        self.assertEqual(self.messages(), [[('Scout', 'hello', False)]])

    def test_focus_army_is_not_the_observer_identity(self):
        self.g.focus = 2
        self.receive(1, 'Scout', 'hello')
        self.receive(2, 'Me', 'observer message', army=-1)
        self.frame(6)
        self.assertEqual(self.messages(), [[('Scout', 'hello', False)]])

    def test_mention_only_respects_filters_and_deduplication(self):
        self.mentions.Save(self.lua.table_from({'showAll': False}))
        self.receive(0, 'Scout', 'ordinary')
        self.receive(1, 'Scout', 'Me, muted', muted=True)
        self.receive(2, 'Ally', 'Me, help', army=3, Id='same')
        self.receive(2.1, 'Ally', 'Me, help', army=3, Id='same')
        self.frame(6)
        self.assertEqual(self.messages(), [])
        self.frame(7)
        self.assertEqual(self.messages(), [[('Ally', 'Me, help', True)]])

    def test_resource_calls_and_non_requests(self):
        detect = self.g.mods['/mods/Microchip-Chat-Mention/modules/requests.lua'].Detect
        for text in ('E', 'eeee!!!!', 'e e e pls', 'give me energy', 'power plz',
                     'need e or we lose', "I'm stalling energy", 'boost me e pls'):
            self.assertEqual(dict(detect(text)), {'Energy': True}, text)
        for text in ('masss', 'm pls', 'Microchip, please give me mass', 'send me mass for arty',
                     'can i have some mass please', 'mass?'):
            self.assertEqual(dict(detect(text)), {'Mass': True}, text)
        for text in ('who needs energy?', 'sent mass 1.2k to Scout', 'thanks for e',
                     "don't need mass", 'we need mass torps', 'need more fire power',
                     'I can send mass', 'build more power', "I'm low on units", 'gg'):
            self.assertIsNone(detect(text), text)

    def test_gifts_are_manual_per_sender_and_resource(self):
        self.mentions.Save(self.lua.table_from({'showAll': False}))
        self.receive(0, 'Scout', 'e pls')
        self.receive(1, 'Ally', 'need energy and mass', army=3)
        self.frame(5)
        self.assertEqual(len(self.g.gifts), 0)
        give = self.g.mods['/mods/Microchip-Chat-Mention/modules/requests.lua'].Give
        first, second = self.g.batches[1][1], self.g.batches[1][2]
        self.assertFalse(give(first, 'Mass', 50))
        self.assertTrue(give(first, 'Energy', 25))
        self.assertFalse(give(first, 'Energy', 100))
        self.assertTrue(give(second, 'Mass', 75))
        self.assertTrue(give(second, 'Energy', 100))
        self.assertEqual([dict(g.Args) for g in self.g.gifts.values()], [
            dict(From=1, To=2, Energy=.25, Mass=0),
            dict(From=1, To=3, Energy=0, Mass=.75),
            dict(From=1, To=3, Energy=1, Mass=0)])

    def test_recheck_before_click(self):
        self.receive(0, 'Scout', 'mass')
        self.frame(5)
        message = self.g.batches[1][1]
        mod = self.g.mods['/mods/Microchip-Chat-Mention/modules/requests.lua']
        for key, value in [('observer', True), ('over', True), ('replay', True),
                           ('enemy', 2), ('focus', 2), ('focus', -1)]:
            self.g[key] = value
            self.assertFalse(mod.Give(message, 'Mass', 50))
            self.g[key] = None
        self.g.armies[2].outOfGame = True
        self.assertFalse(mod.Give(message, 'Mass', 50))
        self.assertEqual(len(self.g.gifts), 0)

    def test_disable_discards_pending_window(self):
        self.receive(1, 'Scout', 'pending')
        self.mentions.Save(self.lua.table_from({'enabled': False}))
        self.mentions.Save(self.lua.table_from({'enabled': True, 'showAll': True}))
        self.frame(9)
        self.assertEqual(self.messages(), [])
