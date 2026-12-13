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
                         DisableHitTest=function() end, SetNeedsFrameUpdate=function() end}
                return timer
            end
            mods = {
                ['/lua/user/prefs.lua'] = {
                    GetFromCurrentProfile=function() return config end,
                    SetToCurrentProfile=function(_, value) config=value end
                },
                ['/lua/maui/group.lua'] = {Group=makeTimer},
                ['/mods/Microchip-Chat-Mention/modules/popup.lua'] = {
                    PushBatch = function(messages) table.insert(batches, messages) end,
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
        self.g.OnReceive(sender, self.lua.table_from(dict(text=text, army=army, to='all', **kwargs)))

    def frame(self, when):
        self.g.now = when
        self.g.timer.OnFrame(self.g.timer, 0.016)

    def messages(self):
        return [[(m.sender, m.text, bool(m.matched)) for m in group.values()]
                for group in self.g.batches.values()]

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
        self.lua.execute("AppendEntry{ArmyID=1, Text='Me echo', Type='Chat', Recipient='all'}")
        self.receive(1, 'Me', 'Me outgoing', army=1)
        self.frame(7)
        self.assertEqual(self.messages(), [])
        self.assertEqual(len(self.g.history), 2)

    def test_locally_sent_id_returning_under_an_alias_stays_out_of_popups(self):
        self.lua.execute("""
            clients = {}
            local message = {text = 'outgoing through sim', army = 1, to = 'all'}
            SendThroughSim(message)
            OnReceive('AnotherArmyNickname', message)
        """)
        self.receive(1, 'Scout', 'still visible', Id='different')
        self.frame(6)
        self.assertEqual(len(self.g.history), 2)
        self.assertEqual(self.messages(), [[('Scout', 'still visible', False)]])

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
