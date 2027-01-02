"""F11 diagnostics tests. Run with the existing Python+lupa test runtime."""
from pathlib import Path
import unittest
from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[2]
MOD = ROOT / 'mods/Microchip-F11-Lag-Connectivity-Screen'

class F11Tests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.core = self.lua.execute((MOD / 'modules/analysis.lua').read_text(encoding='utf-8-sig'))
        self.tracker = self.core.New()

    def clients(self, buffers=None, bridge=True):
        rows = {}
        for i, name in enumerate(('Alice', 'Bob', 'Carol'), 1):
            row = {'uid': str(i), 'name': name, 'connected': True, 'quiet': 0, 'ping': 30, 'local': i == 1}
            if bridge:
                row['fafReNetwork'] = {'version': 1, 'dispatched': 100, 'available': 8,
                    'buffers': {j: 8 for j in range(1, 4)}}
            rows[i] = row
        if buffers is not None:
            rows[1]['fafReNetwork']['buffers'] = buffers
        return self.lua.table_from(rows, recursive=True)

    def test_native_links_join_by_uid_and_leave_session_untouched(self):
        clients = self.clients(bridge=False)
        self.lua.execute("""function ScfaNet_Links() return {peers={
            {id="3",login="Bob",rtt=90,connected=true},
            {id="2",rtt=55,loss=1.25,resends=7,connected=true,path="relayed"}
        }} end""")
        rows = self.core.Snapshot(clients)
        self.assertEqual(rows[2].ping, 55)
        self.assertEqual(rows[3].ping, 90)
        self.assertEqual(clients[2].ping, 30)
        self.assertIn("Relay   Loss 1.2%   Resends 7", self.core.LinkText(rows[2]))
        self.assertFalse(self.core.Ranked(rows)[1].measured)

    def test_wait_extension_and_fallback(self):
        clients = self.clients()
        self.lua.execute("""function ScfaNet_Links() return {waits={[2]={
            waitVersion=1,waitObservedSeconds=20,waitPercent=10,longestWaitMs=50}}} end""")
        rows = self.core.Snapshot(clients)
        self.assertEqual(self.core.Ranked(rows)[1].recentWaitSeconds, 2)
        self.assertEqual(rows[2].fafReNetwork.dispatched, 100)
        self.lua.execute("function ScfaNet_Links() error('not available') end")
        self.assertEqual(self.core.Snapshot(clients)[2].ping, 30)

    def test_stale_or_ambiguous_links_do_not_override_ping(self):
        clients = self.clients()
        for mode, ids in [('server', [2]), ('peer', [2, 2]), ('peer', [35])]:
            self.lua.globals().snapshot = self.lua.table_from(dict(mode=mode, peers=[
                dict(id=i, rtt=1, connected=True) for i in ids]), recursive=True)
            self.lua.execute("function ScfaNet_Links() return snapshot end")
            self.assertEqual(self.core.Snapshot(clients)[2].ping, 30)

    def update(self, clients, now):
        return self.tracker.Update(self.tracker, clients, now)

    def test_persistent_direction_and_recovery(self):
        c = self.clients({1: 8, 2: 0, 3: 9})
        self.assertIsNone(self.update(c, 10)[0][1])
        labels, full = self.update(c, 11.6)
        self.assertTrue(full)
        self.assertIn('waits for Bob', labels[1])  # Alice receives slowly from Bob.
        self.assertIsNone(labels[2])
        self.assertIsNone(self.update(self.clients(), 12)[0][1])
        self.assertIsNone(self.update(c, 12.1)[0][1])

    def test_uniform_cpu_or_pause_does_not_blame_a_pair(self):
        c = self.clients({1: 0, 2: 0, 3: 0})
        self.update(c, 0)
        self.assertIsNone(self.update(c, 10)[0][1])

    def test_worst_incoming_source_is_named_when_multiple_are_delayed(self):
        c = self.clients({1: 8, 2: 0, 3: -4, 4: 10})
        c[4] = self.lua.table_from({'uid': '4', 'name': 'Dave', 'connected': True, 'quiet': 0, 'ping': 30})
        self.update(c, 0)
        self.assertIn('waits for Carol +1', self.update(c, 2)[0][1])

    def test_old_engine_and_local_ping_warning_are_explicit(self):
        c = self.clients(bridge=False)
        c[2]['ping'] = 500
        labels, full = self.update(c, 0)
        self.assertFalse(full)
        self.assertIn('local links only', labels[1])
        self.assertIn('high ping to you', labels[2])
        self.assertNotIn('waits', labels[2])

    def test_disconnected_and_stale_rows_do_not_make_remote_claims(self):
        c = self.clients({1: 8, 2: 0, 3: 9})
        c[2]['quiet'] = 4000
        self.update(c, 0)
        labels, _ = self.update(c, 10)
        self.assertIsNone(labels[1])
        self.assertIn('no packets to you', labels[2])

    def test_roster_change_and_clock_reset_restart_persistence(self):
        c = self.clients({1: 8, 2: 0, 3: 9})
        self.update(c, 0)
        c[3]['uid'] = 'new-player'
        self.assertIsNone(self.update(c, 2)[0][1])
        self.assertIn('waits for Bob', self.update(c, 4)[0][1])
        self.assertIsNone(self.update(c, 1)[0][1])

    def test_ranking_uses_measured_waits_not_ping(self):
        c = self.clients(bridge=False)
        c[2]['ping'], c[3]['ping'] = 20, 350
        for i, percent, longest in ((2, 18, 420), (3, 6, 180)):
            c[i]['fafReNetwork'] = self.lua.table_from({'waitVersion': 1, 'waitObservedSeconds': 30,
                'waitPercent': percent, 'longestWaitMs': longest})
        ranked = self.core.Ranked(c)
        self.assertEqual([ranked[i]['id'] for i in (1, 2)], [2, 3])
        c[3]['fafReNetwork']['waitPercent'] = 18
        c[3]['fafReNetwork']['longestWaitMs'] = 600
        self.assertEqual(self.core.Ranked(c)[1]['id'], 3)
        c[3]['connected'] = False
        self.assertEqual(self.core.Ranked(c)[1]['id'], 2)

    def test_unavailable_waits_are_not_displayed_as_zero(self):
        c = self.clients(bridge=False)
        self.assertFalse(self.core.Ranked(c)[1]['measured'])
        c[3]['fafReNetwork'] = self.lua.table_from({'waitVersion': 1, 'waitObservedSeconds': 30,
            'waitPercent': 0, 'longestWaitMs': 0})
        ranked = self.core.Ranked(c)
        self.assertEqual(ranked[1]['id'], 3)
        self.assertTrue(ranked[1]['measured'])
        c[3]['fafReNetwork']['waitPercent'] = float('nan')
        self.assertFalse(self.core.Ranked(c)[2]['measured'])

    def test_table_keeps_snapshot_untouched_and_closes_cleanly(self):
        c = self.clients(bridge=False)
        c[2]['fafReNetwork'] = self.lua.table_from({'waitVersion': 1, 'waitObservedSeconds': 30,
            'waitPercent': 2, 'longestWaitMs': 100, 'gameWaitSeconds': 120, 'gameWaitPercent': 25})
        g = self.lua.globals(); g.snapshot = c; g.core = self.core
        self.lua.execute("""
            texts = {}; buttons = {}; writes = 0
            function bound(value)
                return setmetatable({value=value or 0, Set=function(self,v) self.value=v end},
                    {__call=function(self) return self.value end})
            end
            function control()
                local c={Width=bound(1600), Height=bound(860), Depth=bound(0)}
                c.SetText=function(self,t) self.text=t; writes=writes+1 end
                c.SetColor=function() writes=writes+1 end
                c.Show=c.SetColor; c.Hide=c.SetColor
                c.Destroy=function() destroyed=true end; c.GetTopmostDepth=function() return 20 end
                return c
            end
            ui={bodyFont='body', UIFile=function(p) return p end, GetNetworkBool=function() return true,true end,
                CreateWorldCover=control, CreateDialogBrackets=control,
                CreateSCXMenuPanelBorder=function() return {tm=control(),bm=control()} end}
            ui.CreateText=function(parent,text) local c=control(); c.text=text; table.insert(texts,c); return c end
            ui.CreateButtonStd=function() local c=control(); table.insert(buttons,c); return c end
            function import(path)
                if string.find(path,'analysis.lua',1,true) then return core end
                if string.find(path,'uiutil.lua',1,true) then return ui end
                if string.find(path,'layouthelpers.lua',1,true) then return setmetatable({}, {__index=function() return function() end end}) end
                if string.find(path,'bitmap.lua',1,true) then return {Bitmap=control} end
                return {FastInterval=function() fast=true end, ResetInterval=function() reset=true end}
            end
            function GetSessionClients() return snapshot end
            function GetSystemTimeSeconds() return 10 end
            function SessionIsMultiplayer() return true end
            function GetFrame() return control() end
            function ConExecute() end; function AddInputCapture() end; function RemoveInputCapture() end
            function ForkThread(fn) return coroutine.create(fn) end; function KillThread() killed=true end
        """)
        self.lua.execute((MOD / 'hook/lua/ui/game/connectivity.lua').read_text(encoding='utf-8-sig'))
        g.CreateUI(); g.PingUpdate()
        self.assertEqual(c[1]['name'], 'Alice')
        text = [v['text'] for _, v in g.texts.items()]
        self.assertIn('Wait 30s', text)
        self.assertIn('Wait game', text)
        self.assertIn('Total wait', text)
        self.assertIn('Avg wait', text)
        self.assertIn('30.0s', text)
        self.assertIn('Ping', text)
        self.assertIn('No wait samples yet. Timing requires a compatible FAF-RE build.', text)
        g.writes = 0
        g.PingUpdate()
        self.assertEqual(g.writes, 0)
        c[2]['ping'] = 35
        g.PingUpdate()
        self.assertEqual(g.writes, 1)
        self.assertIn('35 ms', [v['text'] for _, v in g.texts.items()])
        g.CloseWindow()
        self.assertTrue(g.reset and g.killed and g.destroyed)

    def test_team_band_name_index_refreshes_on_palette_changes(self):
        self.lua.execute('''
            function import() return {} end
            calls = 0
            function GetArmiesTable()
                calls = calls+1
                return {armiesTable={{nickname='Alice'}, {nickname='Bob'}}}
            end
        ''')
        path = ROOT / 'mods/Microchip-Team-Colour-Bands/modules/bands.lua'
        self.lua.execute(path.read_text(encoding='utf-8-sig'))
        g = self.lua.globals()
        g.SetActive(True, self.lua.table_from(['blue', 'green']))
        for _ in range(10):
            self.assertEqual(g.ColourForName('Bob'), 'green')
            self.assertEqual(g.ColourForName('Alice'), 'blue')
            self.assertIsNone(g.ColourForName('Unknown'))
        self.assertEqual(g.calls, 1)
        g.SetActive(True, self.lua.table_from(['blue', 'red']))
        self.assertEqual(g.ColourForName('Bob'), 'red')
        g.SetActive(False)
        self.assertIsNone(g.ColourForName('Bob'))
        self.assertEqual(g.calls, 2)

    def test_total_wait_uses_whole_game_not_rolling_window(self):
        c = self.clients(bridge=False)
        c[2]['fafReNetwork'] = self.lua.table_from({'gameWaitSeconds': 600, 'gameWaitPercent': 12.5})
        row = next(row for _, row in self.core.Ranked(c).items() if row['id'] == 2)
        self.assertEqual(row['totalWaitSeconds'], 75)
        self.tracker = self.core.New()  # opening/closing the UI cannot reset the engine counter
        row = next(row for _, row in self.core.Ranked(c).items() if row['id'] == 2)
        self.assertEqual(row['totalWaitSeconds'], 75)
        c[2]['fafReNetwork']['gameWaitPercent'] = 0
        row = next(row for _, row in self.core.Ranked(c).items() if row['id'] == 2)
        self.assertEqual(row['totalWaitSeconds'], 0)

    def test_average_wait_engine_metrics_and_unavailable(self):
        c = self.clients(bridge=False)
        data = self.lua.table_from({'gameWaitSeconds': 600, 'gameWaitPercent': 12.5,
                                    'gameWaitEpisodes': 150, 'gameAverageWaitMs': 500})
        c[2]['fafReNetwork'] = data
        def average():
            return next(row for _, row in self.core.Ranked(c).items() if row['id'] == 2)['averageWaitMs']
        self.assertEqual(average(), 500)
        for invalid in (None, -1, float('nan'), float('inf')):
            data['gameAverageWaitMs'] = invalid
            self.assertIsNone(average())
        data['gameAverageWaitMs'] = 0
        data['gameWaitEpisodes'] = 0
        self.assertEqual(average(), 0)
        data['gameWaitEpisodes'] = None
        self.assertIsNone(average())

    def test_total_wait_duration_formatting(self):
        fmt = self.core.FormatWaitDuration
        self.assertEqual(fmt(0), '0.0s')
        self.assertEqual(fmt(12.34), '12.3s')
        self.assertEqual(fmt(59.99), '1:00.0')
        self.assertEqual(fmt(75), '1:15.0')
        self.assertEqual(fmt(3723), '1:02:03')
        for invalid in (None, -1, float('nan'), float('inf')):
            self.assertEqual(fmt(invalid), '--')

    def test_hook_functions_are_module_globals(self):
        # FAF's import() hands the hook the module's globals, not the table the file returns.
        g = self.lua.globals()
        for name in ('New', 'Ranked', 'FormatWaitDuration', 'MaxSpeed', 'FormatSpeed', 'SlowestSpeed'):
            self.assertIsNotNone(g[name], name)

    def test_max_speed_marks_the_slowest_connected_client(self):
        c = self.clients()
        c[1].maxSP, c[2].maxSP, c[3].maxSP = 3, -2, 0
        self.assertEqual(self.core.SlowestSpeed(c), -2)
        self.assertEqual(self.core.FormatSpeed(self.core.MaxSpeed(c[1])), '+3')
        self.assertEqual(self.core.FormatSpeed(self.core.MaxSpeed(c[2])), '-2')
        c[2].connected = False
        self.assertEqual(self.core.SlowestSpeed(c), 0)
        c[3].maxSP = 23  # very fast PCs are capped at +10
        self.assertEqual(self.core.FormatSpeed(self.core.MaxSpeed(c[3])), '+10')
        c[3].maxSP = 50  # the engine's value before a first report: unknown, not slowest
        self.assertEqual(self.core.FormatSpeed(self.core.MaxSpeed(c[3])), '--')
        self.assertIsNone(self.core.SlowestSpeed(c))  # only one known speed left
        c[2].connected, c[2].maxSP, c[3].maxSP = True, 3, 3
        self.assertIsNone(self.core.SlowestSpeed(c))  # everyone equal: nobody highlighted

class LagBotTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute((MOD / 'modules/lagbot.lua').read_text(encoding='utf-8-sig'))
        self.g = self.lua.globals()

    def test_questions_from_replay_chat(self):
        for text in ('lag', ' LAG ', 'lag?', 'who lag?', 'who lags', 'whos lagging', "who's lagging", 'whose lagging',
                     'who is actually lagging?', 'someone lagging', 'laggy???', 'am i lagging ?', 'Who LAGS'):
            self.assertTrue(self.g.IsLagQuestion(text), text)

    def test_ignores_complaints_and_bot_replies(self):
        for text in ('this lag', 'bit laggy', 'lag fest', 'flag the nuke?', 'Bot: Top lagger is Bob (5.0s).', None):
            self.assertFalse(self.g.IsLagQuestion(text), text)

    def test_packet_loss_alone_is_not_a_stall(self):
        rows = self.lua.table_from([dict(client=dict(name="Pat", connected=True,
            link=dict(connected=True, loss=2.5)))], recursive=True)
        self.assertEqual(self.g.ReplyText(rows, str),
                         "Bot: No measured stall. My link to Pat shows 2.5% loss.")
        rows[1].totalWaitSeconds = 3
        self.assertIn("My link to Pat: 2.5% loss.", self.g.ReplyText(rows, str))

    def test_reply_names_top_lagger(self):
        fmt = self.lua.eval('function(s) return s .. "s" end')
        ranked = self.lua.table_from([{'client': {'name': 'Bob'}, 'totalWaitSeconds': 12, 'recentWaitSeconds': 0.5},
                                      {'client': {'name': 'Cat'}, 'totalWaitSeconds': 4, 'recentWaitSeconds': 3}], recursive=True)
        self.assertEqual(self.g.ReplyText(ranked, fmt), 'Bot: Most game lag: Bob (12s total). Last 30s: Cat (3s).')
        quiet = self.lua.table_from([{'client': {'name': 'Bob'}, 'totalWaitSeconds': 12, 'recentWaitSeconds': 0}], recursive=True)
        self.assertEqual(self.g.ReplyText(quiet, fmt), 'Bot: Most game lag: Bob (12s total). Last 30s: nobody.')
        self.assertEqual(self.g.ReplyText(self.lua.table_from([]), fmt), 'Bot: No lag measured yet.')

    def test_reply_adds_slowest_sim_speed(self):
        fmt = self.lua.eval('function(s) return s .. "s" end')
        ranked = self.lua.table_from([{'client': {'name': 'Bob'}, 'totalWaitSeconds': 12, 'recentWaitSeconds': 0}], recursive=True)
        slow = self.lua.table_from({'names': self.lua.table_from(['Hendog']), 'rate': -2})
        self.assertEqual(self.g.ReplyText(ranked, fmt, slow),
                         'Bot: Most game lag: Bob (12s total). Last 30s: nobody. Slowest sim: Hendog (-2).')
        self.assertEqual(self.g.ReplyText(self.lua.table_from([]), fmt, slow), 'Bot: No lag measured yet. Slowest sim: Hendog (-2).')
        self.assertEqual(self.g.ReplyText(ranked, fmt, None), 'Bot: Most game lag: Bob (12s total). Last 30s: nobody.')

    def test_slowest_players_from_clients(self):
        core = self.lua.execute((MOD / 'modules/analysis.lua').read_text(encoding='utf-8-sig'))
        clients = self.lua.table_from({1: {'name': 'Me', 'connected': True, 'maxSP': 3},
                                       2: {'name': 'Hendog', 'connected': True, 'maxSP': -2},
                                       3: {'name': 'Gone', 'connected': False, 'maxSP': -9}}, recursive=True)
        slow = self.g.SlowestPlayers(clients, core)
        self.assertEqual(slow.rate, -2)
        self.assertEqual(list(slow.names.values()), ['Hendog'])
        same = self.lua.table_from({1: {'name': 'A', 'connected': True, 'maxSP': 1}, 2: {'name': 'B', 'connected': True, 'maxSP': 1}}, recursive=True)
        self.assertIsNone(self.g.SlowestPlayers(same, core))

    def test_recent_wait_seconds_from_engine_window(self):
        core = self.lua.execute((MOD / 'modules/analysis.lua').read_text(encoding='utf-8-sig'))
        clients = self.lua.table_from({1: {'uid': '1', 'name': 'Bob', 'connected': True, 'fafReNetwork': {
            'waitVersion': 1, 'waitObservedSeconds': 30, 'waitPercent': 10, 'longestWaitMs': 400}}}, recursive=True)
        self.assertAlmostEqual(core.Ranked(clients)[1].recentWaitSeconds, 3.0)

if __name__ == '__main__': unittest.main()
