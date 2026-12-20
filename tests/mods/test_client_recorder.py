from pathlib import Path
import unittest

from lupa.lua51 import LuaRuntime


MOD = Path(__file__).resolve().parents[2] / "mods/Microchip-Client-Test"


class RecorderTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute((MOD / 'modules/networkrecorder.lua').read_text())
        self.lua.execute("""
            local recorder = {New=New}
            logs, prefs, starts, now = {}, {}, 0, 10
            multiplayer = true
            clients = {
                [1]={name='Here', ['local']=true, connected=true, ping=999},
                [3]={name='Friend', connected=true, ping=84, quiet=10,
                    fafReNetwork={waitPercent=2, buffers={[1]=20}}},
                [4]={name='Away', connected=false, ping=810},
            }
            function GetPreference(key, fallback) return prefs[key] or fallback end
            function DiskGetFileInfo(path)
                assert(path=='/scfa/lua/diagnostics/networkrecorder.lua')
                return builtIn
            end
            function CreateUI() return 'created' end
            function SessionIsMultiplayer() return multiplayer end
            function LOG(line) table.insert(logs, line) end
            function WARN(line) error(line) end
            function GetSessionClients() return clients end
            function GetSystemTimeSeconds() return now end
            function GameTick() return now*10 end
            function import(path)
                assert(path=='/mods/Microchip-Client-Test/modules/networkrecorder.lua')
                return recorder
            end
            function WaitSeconds(duration) wait=duration; coroutine.yield() end
            function ForkThread(fn)
                starts=starts+1
                job=coroutine.create(fn)
                assert(coroutine.resume(job))
                return job
            end
            function KillThread(t) assert(t==job); job=nil end
        """)
        self.lua.execute((MOD / 'hook/lua/ui/game/gamemain.lua').read_text())

    def test_opt_in_live_multiplayer_only(self):
        self.lua.execute("""
            CreateUI(false)
            prefs.microchip_client_test_recording='off'
            CreateUI(false)
            prefs.microchip_client_test_recording=true
            CreateUI(true)
            multiplayer=false
            CreateUI(false)
            assert(starts==0)
        """)

    def test_engine_recorder_takes_precedence_only_when_available(self):
        self.lua.execute("""
            prefs.microchip_client_test_recording=true
            prefs.microchip_network_diagnostics=true
            builtIn=true; CreateUI(false); assert(starts==0)
            builtIn=false; CreateUI(false); assert(starts==1)
            builtIn=true; CreateUI(false); assert(starts==1 and not job)
            prefs.microchip_network_diagnostics=false
            CreateUI(false); assert(starts==2)
        """)

    def test_light_summary_does_not_sort_or_inspect_buffers(self):
        self.lua.execute("""
            prefs.microchip_client_test_recording='light'
            table.sort=function() error('unexpected sort') end
            clients[3].fafReNetwork.buffers=setmetatable({}, {__index=function() error('unexpected buffers') end})
            CreateUI(false); assert(starts==1 and wait==5 and table.getn(logs)==2)
            assert(string.find(logs[2],'remote_peers=2 connected=1 max_ping_ms=84.000 max_quiet_ms=10.000 max_wait_pct=2.000',1,true))
            assert(not string.find(logs[2],'Friend') and not string.find(logs[2],'buffers'))
            now=15; clients[3].fafReNetwork=nil; clients[3].ping=0/0
            assert(coroutine.resume(job)); assert(table.getn(logs)==3)
            assert(string.find(logs[3],'ticks_per_second=10.000',1,true))
            assert(string.find(logs[3],'max_wait_pct=-',1,true) and string.find(logs[3],'max_ping_ms=-',1,true))
            clients={}; assert(coroutine.resume(job)); assert(coroutine.status(job)=='dead')
        """)

    def test_legacy_opt_in_keeps_detailed_output(self):
        self.lua.execute("""
            for _, mode in ipairs({true, 'detailed'}) do
                logs={}
                prefs.microchip_client_test_recording=mode
                CreateUI(false); assert(wait==2 and table.getn(logs)==5)
                assert(string.find(logs[4], 'name="Friend"',1,true))
                assert(string.find(logs[4], 'buffers=[1:20.000]',1,true))
            end
        """)


if __name__ == '__main__':
    unittest.main()
