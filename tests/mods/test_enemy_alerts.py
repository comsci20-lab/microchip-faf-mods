from pathlib import Path
import unittest

from lupa.lua51 import LuaRuntime


MOD = Path(__file__).resolve().parents[2] / 'mods/Microchip-Enemy-Unit-Alert'


class AlertTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime()
        self.run_lua = self.lua.execute
        self.run_lua('''
            function noop() end
            tick, scans, sends, moves, chats = 0, 0, {}, {}, 0
            function GetFocusArmy() return 1 end
            function GameTick() return tick end
            function GetSystemTimeSeconds() return tick / 10 end
            function GetArmiesTable() return {armiesTable={{color='red',nickname='me'}}} end
            function SessionIsReplay() return false end
            IsObserver = SessionIsReplay
            function import(path) return _G end
            function LOC(name) return name end
            function table.merged(a,b)
                local result={}
                for k,v in pairs(a) do result[k]=v end
                for k,v in pairs(b) do result[k]=v end
                return result
            end
            function table.getsize(t) local n=0 for k in pairs(t) do n=n+1 end return n end
            function SimCallback(t) table.insert(sends,t.Args) end
            function UpdateMarker(t) table.insert(moves,t) end
            function SessionSendChatMessage() chats=chats+1 end
            SetToCurrentProfile, DisplayPing, FindClients, CreateUI, BeginSession = noop,noop,noop,noop,noop
            function ForkThread(f,arg) thread=coroutine.create(f) end
            WaitSeconds,WaitTicks = coroutine.yield,coroutine.yield
            function step(t)
                tick=t
                local ok,msg=coroutine.resume(thread,1)
                assert(ok,msg)
            end
            function snapshot(units) MicrochipReceiveSightings({army=1,units=units}) end
            function unit(id,x,structure)
                return {id=id,blueprint='u',position={x,0,1},structure=structure}
            end
            __blueprints={u={Description='bomber',Categories={'STRATEGICBOMBER','TECH3'}}}
            PingTypes={attack={Attack=true},marker={Marker=true}}
            OriginalFocusArmy=1
            function options(marker,ping,chat,units)
                Save({enabled=true,marker=marker,ping=ping,chat=chat,units=units or {},
                      repeatDelay=0,overallPingDelay=0})
            end
        ''')
        for name in ('modules/settings.lua', 'modules/groups.lua', 'hook/lua/ui/game/ping.lua',
                     'hook/lua/ui/game/gamemain.lua', 'hook/lua/simInit.lua'):
            self.run_lua((MOD / name).read_text(encoding='utf-8'))
        self.run_lua('''
            local build=Build
            function Build(t) scans=scans+1 return build(t) end
            CreateUI(false)
        ''')

    def test_one_scan_per_snapshot_rules_refresh_and_queue_drain(self):
        self.run_lua('''
            options(true,true,false)
            snapshot({unit(1,0)})
            step(0) step(5) step(15)
            assert(scans==1 and #sends==2 and sends[1].Attack and sends[2].Marker)
            options(false,true,false,{u=false})
            step(20)
            assert(scans==2 and #sends==2)
            MicrochipReceiveSightings({army=2,units={unit(2,0)}})
            step(30)
            assert(scans==2)
        ''')

    def test_repeated_movement_has_one_pending_marker_and_ping_at_latest_position(self):
        self.run_lua('''
            options(true,true,false)
            for i=0,10 do snapshot({unit(1,i*2)}) step(i) end
            step(12) step(24)
            assert(#sends==3 and sends[2].Marker and sends[3].Attack)
            assert(sends[2].Location[1]==20 and sends[3].Location[1]==20)
            local marker=sends[2] marker.ID=1 DisplayPing({marker})
            snapshot({unit(1,30)}) step(36)
            assert(#sends==4 and sends[4].Attack and #moves==1 and moves[1].Action=='move')
            MicrochipClearActiveAlerts()
            assert(#moves==2 and moves[2].Action=='delete')
        ''')

    def test_bulk_clear_keeps_faf_cached_array_length_in_sync(self):
        self.run_lua('''
            local insert,remove=table.insert,table.remove
            local lengths={}
            table.getn=function(t) return lengths[t] or #t end
            table.insert=function(t,...)
                assert(table.getn(t)==#t)
                insert(t,...)
                lengths[t]=#t
            end
            table.remove=function(t,i)
                assert(table.getn(t)==#t)
                local v=remove(t,i)
                lengths[t]=#t
                return v
            end
            options(true,true,false)
            Settings().overallPingDelay=10
            snapshot({unit(1,0),unit(2,60)}) step(0)
            MicrochipClearActiveAlerts()
            snapshot({unit(3,200)}) step(15)
            assert(#sends==2 and sends[1].Attack and sends[2].MicrochipAlertUnit==3)
        ''')

    def test_retired_ack_does_not_consume_a_new_request(self):
        self.run_lua('''
            function request() return {Owner=0,Marker=true,Location={0,0,0}} end
            MicrochipRequestMarker(1,request())
            MicrochipRetireSighting(1,0)
            assert(not MicrochipTrackedSightings()[1] and not MicrochipRetryMarker(0,51))
            MicrochipRequestMarker(1,request())
            sends[1].ID=4 DisplayPing({sends[1]})
            assert(#moves==1 and moves[1].ID==4 and moves[1].Action=='delete')
            assert(MicrochipRetryMarker(0,51))
            sends[2].ID=5 DisplayPing({sends[2]})
            sends[3].ID=6 DisplayPing({sends[3]})
            assert(#moves==2 and moves[2].ID==6 and moves[2].Action=='delete')
            assert(not MicrochipRetryMarker(0,110))
        ''')

    def test_missing_ack_does_not_pin_or_retry_forever(self):
        self.run_lua('''
            options(true,false,false)
            snapshot({unit(1,0)}) step(0)
            snapshot({unit(1,25)}) step(15)
            snapshot({}) step(30)
            for t=50,1000,50 do step(t) end
            assert(#sends==6 and sends[2].Location[1]==25 and not MicrochipTrackedSightings()[1])
        ''')

    def test_rule_removal_cancels_queued_and_pending_work(self):
        self.run_lua('''
            options(true,true,false)
            snapshot({unit(1,0)}) step(0)
            options(true,true,false,{u=false})
            step(15)
            assert(#sends==1 and sends[1].Attack)
            options(true,false,false)
            snapshot({unit(2,0)}) step(20)
            assert(#sends==2 and sends[2].Marker)
            options(true,false,false,{u=false})
            step(100)
            assert(#sends==2 and not MicrochipTrackedSightings()[2])
        ''')

    def test_mobile_history_ages_out_but_buildings_and_active_markers_stay(self):
        self.run_lua('''
            options(true,false,true)
            local units={unit(1,0),unit(2,90,true),unit(3,180)}
            snapshot(units) step(0)
            sends[1].ID=5 DisplayPing({sends[1]})
            MicrochipClearActiveAlerts()
            -- Add a fresh contact whose marker survives the cleanup interval.
            units={units[1],units[2],units[3],unit(4,300)}
            snapshot(units) step(15)
            sends[2].ID=6 DisplayPing({sends[2]})
            assert(chats==4)
            snapshot({}) step(30) step(3100)
            snapshot(units) step(3200)
            assert(chats==6 and sends[3].MicrochipAlertUnit==1)
            assert(MicrochipTrackedSightings()[4])
        ''')

    def test_sim_only_sends_currently_visible_enemy_units_and_true_flags(self):
        self.run_lua('''
            categories={SELECTABLE=1,STRUCTURE=2,BOMBER=3,STRATEGICBOMBER=4}
            function EntityCategoryContains(cat,u) return u[cat] or false end
            function IsEnemy(a,b) return a~=b end
            function fighter(id,seen)
                return {UnitId='u',GetEntityId=function() return id end,
                    GetPosition=function() return {1,2,3} end,GetFractionComplete=function() return 1 end,
                    GetBlip=function(self,a)
                        assert(a==1)
                        return {IsSeenNow=function(self,army) return seen and army==1 end}
                    end}
            end
            local a,b,c=fighter(1,true),fighter(2,false),fighter(3,true)
            c.Dead=true
            ArmyBrains={{GetArmyIndex=function() return 1 end,GetListOfUnits=error},
                        {GetArmyIndex=function() return 2 end,GetListOfUnits=function() return {a,b,c} end}}
            Sync={}
            BeginSession()
            step(0)
            local sample=Sync.MicrochipEnemyUnitAlert
            assert(sample.army==1 and #sample.units==1 and sample.units[1].id==1)
            assert(table.getsize(sample.units[1])==3)
            a[3],a[4]=true,true
            step(5)
            local u=Sync.MicrochipEnemyUnitAlert.units[1]
            assert(u.bomber and u.strategic)
        ''')
