"""Chat routing tests: translations must only append locally after filtering."""
from pathlib import Path
import unittest
from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[2]


class ChatTests(unittest.TestCase):
    def load_hook(self, modern=True, legacy=False, bridge=True):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.globals().modern = modern
        self.lua.globals().legacy = legacy
        self.lua.globals().bridge = bridge
        self.lua.execute('''
            entries = {}; requests = {}; callbacks = {}; resets = 0
            MicrochipQueueTranslation = bridge and function() end or nil
            GetFocusArmy = function() return 1 end
            GetSessionClients = function() return {{name='Me', ['local']=true}} end
            OnReceive = function(sender, message) AppendEntry(message) end
            table.copy = function(t) local n={} for k,v in pairs(t) do n[k]=v end return n end
            AppendEntry = function(e) table.insert(entries, e) end
            translator = {
              Reset = function() resets=resets+1 end,
              Translate = function(text, cb) table.insert(requests,text); table.insert(callbacks,cb) end
            }
            function DiskGetFileInfo(path)
                if (modern and path == '/scfa/lua/ui/translation.lua') or
                   (legacy and path == '/fafengine/lua/ui/translation.lua') then return {} end
            end
            function import(path)
                assert(DiskGetFileInfo(path), 'unable to find ' .. path)
                imported = path
                return translator
            end
        ''')
        source = ROOT/'mods/Microchip-Offline-Chat/hook/lua/ui/game/chat/ChatController.lua'
        self.lua.execute(source.read_text(encoding='utf-8-sig'))

    def setUp(self):
        self.load_hook()

    def test_prefers_current_mount_and_supports_legacy_mount(self):
        for modern, expected in [(True, '/scfa/lua/ui/translation.lua'), (False, '/fafengine/lua/ui/translation.lua')]:
            with self.subTest(modern=modern):
                self.load_hook(modern=modern, legacy=True)
                self.assertEqual(self.lua.globals().imported, expected)
                self.assertEqual(self.lua.globals().resets, 1)

    def test_chat_survives_absent_helper_or_bridge(self):
        for modern, bridge in [(False, True), (True, False)]:
            with self.subTest(modern=modern, bridge=bridge):
                self.load_hook(modern=modern, bridge=bridge)
                self.lua.execute("OnReceive('Ally', {ArmyID=2, Text='hello'})")
                self.assertEqual(len(self.lua.globals().entries), 1)
                self.assertIsNone(self.lua.globals().imported)

    def test_only_local_append_and_preserves_channel(self):
        self.lua.execute("AppendEntry{ArmyID=2,Name='Ally:',Text='bonjour',Recipient='allies',Id='unique'}")
        self.lua.execute("callbacks[1]('[English / FR] hello')")
        g = self.lua.globals()
        self.assertEqual(len(g.entries), 2)
        self.assertEqual(g.entries[2].Recipient, 'allies')
        self.assertEqual(g.entries[2].Name, 'Ally:')
        self.assertIsNone(g.entries[2].Id)
        self.assertEqual(g.entries[1].Id, 'unique')
        self.assertEqual(len(g.requests), 1)  # no recursive translation

    def test_system_and_camera_not_translated(self):
        self.lua.execute("AppendEntry{ArmyID=0,Text='system'}; AppendEntry{ArmyID=2,Text='camera',Camera={}}")
        self.assertEqual(len(self.lua.globals().requests), 0)
        self.assertEqual(len(self.lua.globals().entries), 2)

    def test_own_message_not_translated_or_repeated(self):
        self.lua.execute("OnReceive('Me', {ArmyID=1,Name='Me:',Text='bonjour',Id='own'})")
        self.assertEqual(len(self.lua.globals().entries), 1)
        self.assertEqual(len(self.lua.globals().requests), 0)

    def test_remote_observer_with_own_army_fallback_still_translates(self):
        self.lua.execute("OnReceive('Other', {ArmyID=1,Name='Other:',Text='bonjour',Id='other'})")
        self.assertEqual(len(self.lua.globals().requests), 1)

    def test_own_private_echo_not_translated(self):
        self.lua.execute("AppendEntry{ArmyID=1,Name='To Ally:',Text='bonjour'}")
        self.assertEqual(len(self.lua.globals().requests), 0)


if __name__ == '__main__':
    unittest.main()
