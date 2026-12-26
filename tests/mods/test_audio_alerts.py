import unittest
from pathlib import Path

from lupa.lua51 import LuaRuntime

MOD = Path(__file__).resolve().parents[2] / "mods/Microchip-Audio-Alerts"


class AudioAlerts(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime()
        self.run_lua = self.lua.execute
        self.run_lua("""
            function import() return _G end
            function GetFromCurrentProfile() return saved end
            function SetToCurrentProfile(_, value) saved = value end
            function SavePreferences() flushed = true end
            function GetSystemTimeSeconds() return time end
            function Sound(info) return info end
            function PlaySound(sound) played = sound.Bank end
            function check(t, energy, mass, expected)
                time, played = t, nil
                Update({stored={ENERGY=energy,MASS=mass}, maxStorage={ENERGY=100,MASS=200}})
                assert(played == (expected and "MicrochipVoice0" .. expected), tostring(t))
            end
        """)
        self.run_lua((MOD / "modules/alerts.lua").read_text())

    def test_thresholds_and_escalation(self):
        self.run_lua("""
            assert(Delay() == 5)
            check(0, 10, 20)
            check(1, 9, 20, 1)
            check(5.9, 9, 20)
            check(6, 9, 20, 1)
            check(8, 0, 20, 3)
            check(10, 1, 20)
            check(11, 0, 20)
            check(13, 0, 20, 3)
            check(18, 11, 20)
            check(19, 11, 19, 2)
            check(21, 11, 0, 4)
            check(26, 11, 0, 4)
            check(31, 11, 20)
        """)

    def test_both_resources_and_settings(self):
        self.run_lua("""
            Save(7)
            assert(flushed and Delay() == 7)
            check(0, 0, 0, 3)
            check(1, 0, 0)
            check(2, 0, 0, 4)
            check(5, 0, 0)
            check(7, 0, 0, 3)
            check(9, 0, 0, 4)
            check(14, 0, 0, 3)
            check(16, 10, 20)
            check(17, 10, 20)
        """)
