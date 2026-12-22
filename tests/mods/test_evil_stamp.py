from pathlib import Path
import unittest
from lupa.lua51 import LuaRuntime

ROOT=Path(__file__).resolve().parents[2]
MOD=ROOT/'mods/Microchip-Evil-Stamp'


class StampTests(unittest.TestCase):
    def setUp(self):
        self.lua=LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute('math.huge=nil')
        self.lua.execute((MOD/'modules/drawing.lua').read_text(encoding='utf-8-sig'))

    def test_approved_geometry_within_normal_limits(self):
        self.lua.execute('''
            assert(table.getn(Paths)==3)
            local count=0
            for _,path in ipairs(Paths) do assert(table.getn(path)<=128); count=count+table.getn(path) end
            assert(count==50 and table.getn(Paths[1])==41)
        ''')

    def test_husky_geometry_and_unknown_design(self):
        self.lua.execute("""
            local p=Project(function(x,y) return {x,0,y} end,{500,400},2,{0,0,1000,800},{1000,800},'husky')
            assert(table.getn(p)==13)
            local count=0
            for _,stroke in ipairs(p) do count=count+table.getn(stroke.CoordinatesX) end
            assert(count<128)
            assert(Project(function(x,y) return {x,0,y} end,{500,400},2,{0,0,1000,800},nil,'unknown')==nil)
        """)

    def test_husky_face_fits_manual_and_commander_stamps(self):
        self.lua.execute("""
            for _,scale in ipairs({2,0.1}) do
                local strokes=Project(function(x,y) return {x,0,y} end,{500,400},scale,
                    {0,0,1000,800},{1000,800},'husky_face')
                local points=0
                for _,stroke in ipairs(strokes) do points=points+table.getn(stroke.CoordinatesX) end
                assert(table.getn(strokes)==14 and points==94 and points<=128)
            end
        """)

    def test_screen_to_ground_projection_preserves_shape(self):
        self.lua.execute('''
            local p=Project(function(x,y) return {x,13,y} end,{500,400},2,{0,0,1000,800},{1000,800})
            assert(table.getn(p)==3 and table.getn(p[1].CoordinatesX)==41)
            assert(p[1].CoordinatesX[1]==420 and p[1].CoordinatesZ[1]==320 and p[1].CoordinatesY[1]==13)
        ''')

    def test_rejects_partial_and_out_of_map_drawings(self):
        self.lua.execute('''
            assert(Project(function(x,y) return {x,0,y} end,{2,400},2,{0,0,1000,800},{1000,800})==nil)
            assert(Project(function() return {2000,0,2000} end,{500,400},2,{0,0,1000,800},{1000,800})==nil)
            assert(Project(function() return {1/0,0,10} end,{500,400},2,{0,0,1000,800},{1000,800})==nil)
            assert(Project(function() return {0/0,0,10} end,{500,400},2,{0,0,1000,800},{1000,800})==nil)
        ''')

    def test_rejects_modified_over_budget_paths(self):
        self.lua.execute('''
            for i=1,80 do table.insert(Paths[1],{0,0}) end
            assert(Project(function(x,y) return {x,0,y} end,{500,400},2,{0,0,1000,800})==nil)
        ''')

    def test_hotkey_overlay_does_not_modify_saved_mapping(self):
        self.lua.execute('''
            original={['Shift-Ctrl-L']='factory',A='attack'}
            function GetCurrentKeyMap() return original end
            function NormalizeKeyBinding(k) return k=='Shift-Ctrl-L' and 'Ctrl-Shift-L' or k end
            table.copy=function(t) local r={} for k,v in pairs(t) do r[k]=v end return r end
        ''')
        self.lua.execute((MOD/'hook/lua/keymap/keymapper.lua').read_text(encoding='utf-8-sig'))
        self.lua.execute("local m=GetCurrentKeyMap(); assert(m['Ctrl-Shift-L']=='microchip_evil_stamp' and m['Shift-Ctrl-L']==nil and m.A=='attack'); assert(original['Shift-Ctrl-L']=='factory')")

    def test_shortcut_registered_when_ui_opens(self):
        self.lua.execute("function CreateUI(replay) created=replay end; function IN_AddKeyMapTable(t) bindings=t end")
        self.lua.execute((MOD/'hook/lua/ui/game/gamemain.lua').read_text(encoding='utf-8-sig'))
        self.lua.execute("CreateUI(true); assert(created==true); assert(string.find(bindings['Ctrl-Shift-L'].action,'picker.lua',1,true))")

    def test_picker_waits_for_selection_and_cancel_sends_nothing(self):
        self.lua.execute("""
            published=0; prepared=0; buttons={}; icons={}; captured=false
            function control()
                return {Width={Set=function() end},Height={Set=function() end},Depth={Set=function() end},
                    GetTopmostDepth=function() return 0 end,Destroy=function(self) self.dead=true end,
                    Disable=function(self) self.disabled=true end,
                    SetAlpha=function(self,a) self.alpha=a end}
            end
            function GetFrame() return control() end
            function GetMouseScreenPos() return {500,400} end
            function IsDestroyed(c) return c.dead end
            function AddInputCapture() captured=true end
            function RemoveInputCapture() captured=false end
            function import(path)
                if string.find(path,'stamp.lua',1,true) then return {
                    Prepare=function(id,mouse)
                        prepared=prepared+1; assert(mouse[1]==500)
                        if id~=unavailable then return {id=id} end
                    end,
                    Request=function(d) published=published+1; chosen=d.id end} end
                if string.find(path,'uiutil',1,true) then return {bodyFont='body',VK_ESCAPE=27,UIFile=function(p) return p end,
                    CreateWorldCover=control,CreateSCXMenuPanelBorder=control,CreateText=control,
                    CreateButtonStd=function(parent,path,label) local b=control(); buttons[label]=b; return b end} end
                if string.find(path,'bitmap',1,true) then return {Bitmap=function(parent,texture)
                    local bitmap=control()
                    local id=string.match(texture,'/icons/(.+)%.dds$')
                    if id then icons[id]=bitmap end
                    return bitmap
                end} end
                return setmetatable({}, {__index=function() return function() end end})
            end
        """)
        self.lua.execute((MOD/'modules/picker.lua').read_text(encoding='utf-8-sig'))
        self.lua.execute("""
            Toggle(); assert(prepared==3 and published==0 and captured)
            buttons['Drunk Husky'].OnClick(); assert(published==1 and chosen=='husky' and not captured)
            Toggle(); buttons.Cancel.OnClick(); assert(published==1 and not captured)
            Toggle(); Toggle(); assert(published==1 and not captured)
            Toggle(); buttons.Husky.OnClick(); assert(published==2 and chosen=='husky_face' and not captured)
            local click={Type='ButtonPress',Modifiers={Left=true}}
            Toggle(); assert(icons.mc and icons.husky and icons.husky_face)
            icons.husky_face:HandleEvent(click)
            assert(published==3 and chosen=='husky_face' and not captured)
            unavailable='husky_face'; Toggle()
            assert(buttons.Husky.disabled and icons.husky_face.alpha<1)
            icons.husky_face:HandleEvent(click)
            assert(published==3 and captured)
            buttons.Cancel.OnClick()
        """)
        for design in ('mc','husky','husky_face'):
            self.assertEqual((MOD/'icons'/f'{design}.dds').read_bytes()[:4], b'DDS ')

    def test_normal_painting_adapter_and_cooldown(self):
        self.lua.execute('''
            drawing={Project=Project}
            now=100; shared=0; destroyed=0; enabled=false
            view={Depth=function() return 1 end,IsHidden=function() return false end,HitTest=function() return true end,
                  Left=function() return 0 end,Top=function() return 0 end,Right=function() return 1000 end,Bottom=function() return 800 end,
                  }
            view.PaintingCanvas={IsEnabledByGameOptions=function() return enabled end,
                Adapter={SharePaintingBrushStroke=function(self,s) shared=shared+1; assert(table.getn(s.points.CoordinatesX)<=128) end}}
            function import(path)
                if string.find(path,'drawing') then return drawing end
                if string.find(path,'worldview') then return {GetWorldViews=function() return {view} end} end
                if string.find(path,'layouthelpers') then return {ScaleNumber=function(n) return n end} end
                if string.find(path,'BrushStroke') then return {CreateBrushStroke=function(p,c)
                    return {points=p,Destroy=function() destroyed=destroyed+1 end} end} end
                if string.find(path,'gamemain') then return {gameUIHidden=false} end
                if string.find(path,'commandmode') then return {InCommandMode=function() return false end} end
                error(path)
            end
            function UnProject(v,p) assert(v==view); return {p[1],0,p[2]} end
            function CurrentTime() return now end
            function GetMouseScreenPos() return {500,400} end
            function IsDestroyed() return false end
            function SessionGetScenarioInfo() return {size={1000,800}} end
            function GetFocusArmy() return 1 end
            function GetArmiesTable() return {armiesTable={{color='ffffffff'}}} end
            function LOG() end
        ''')
        self.lua.execute((MOD/'modules/ink.lua').read_text())
        self.lua.execute("""
            ink={Record=Record,Fits=Fits}
            local oldImport=import
            function import(path)
                if string.find(path,'/ink.lua',1,true) then return ink end
                return oldImport(path)
            end
            function WaitSeconds() coroutine.yield() end
            function ForkThread(fn) job=coroutine.create(fn); assert(coroutine.resume(job)); return job end
        """)
        self.lua.execute((MOD/'modules/stamp.lua').read_text(encoding='utf-8-sig'))
        self.lua.execute('''
            assert(Stamp()==false and shared==0)
            enabled=true; assert(Stamp()==true and shared==3 and destroyed==3)
            assert(Stamp()==true and shared==3)
            now=106; assert(coroutine.resume(job)); assert(shared==6)
            now=115; ink.Record(100)
            assert(Stamp()==true and shared==6)
            now=119; assert(coroutine.resume(job)); assert(shared==6)
            now=120; assert(coroutine.resume(job)); assert(shared==9 and coroutine.status(job)=='dead')
            now=1; assert(Stamp()==true and shared==12)
        ''')


class AssignmentTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute("""
            tick, starts, broadcasts, avatarReads, lookups = 0, 0, 0, 0, 0
            mappings, stamped, menus, UnitData = {}, {}, {}, {}
            local function commander(army)
                return { GetArmy=function() return army end, GetEntityId=function() return army end,
                    IsDead=function() return false end, GetPosition=function() return {army,0,0} end }
            end
            units={commander(1), commander(2), commander(3)}
            local function control() return {SetItem=function(self,i) self.selected=i end} end
            local function noop() end
            function import(path)
                if string.find(path,'prefs.lua',1,true) then return {
                    GetFromCurrentProfile=function() return mappings end,
                    SetToCurrentProfile=function(_,v) assert(v==mappings) end} end
                if string.find(path,'stamp.lua',1,true) then return {
                    Beside=function(design,position)
                        table.insert(stamped, design..position[1]); return true
                    end} end
                if string.find(path,'gamemain.lua',1,true) then return {
                    RegisterChatFunc=function(fn,kind) received=fn; assert(kind=='MicrochipStampCommander') end} end
                if string.find(path,'ChatController.lua',1,true) then return {FindClients=function() return {2} end} end
                if string.find(path,'combo.lua',1,true) then return {Combo=function()
                    local box=control(); box.AddItems=noop; table.insert(menus,box); return box
                end} end
                if string.find(path,'bitmap.lua',1,true) then return {Bitmap=function()
                    return {Width={Set=noop},Height={Set=noop},SetSolidColor=noop}
                end} end
                if string.find(path,'popup.lua',1,true) then return {Popup=control} end
                if string.find(path,'uiutil.lua',1,true) then return {CreateText=control,CreateButtonStd=control} end
                return setmetatable({}, {__index=function() return noop end})
            end
            function GetFrame() return {} end
            function GetArmiesTable()
                return {armiesTable={{human=true,nickname='Me'}, {human=true,nickname='Ally'}, {human=true,nickname='Enemy'}}}
            end
            function GetFocusArmy() return 1 end
            function GetArmyAvatars() avatarReads=avatarReads+1; return {units[1]} end
            function IsAlly(_,army) return army~=3 end
            function IsObserver() return false end
            function GameTick() return tick end
            function SessionIsMultiplayer() return multiplayer end
            function SessionIsGameOver() return false end
            function SessionSendChatMessage(players,msg)
                assert(players[1]==2 and msg.id==1); broadcasts=broadcasts+1
            end
            function GetUnitById(id) lookups=lookups+1; return units[id] end
            function GetRolloverInfo() return hover and {userUnit=hover} end
            categories={COMMAND='command'}
            function EntityCategoryContains() return true end
            function WaitSeconds() coroutine.yield() end
            function ForkThread(fn)
                starts=starts+1; job=coroutine.create(fn); assert(coroutine.resume(job)); return job
            end
            function step(t) tick=t; assert(coroutine.resume(job)) end
        """)
        self.lua.execute((MOD / 'modules/assignments.lua').read_text())

    def test_idle_multiplayer_broadcasts_once_then_restarts_on_assignment_edit(self):
        self.lua.execute("""
            multiplayer=true; Start(); step(1199); assert(avatarReads==0 and broadcasts==0)
            step(1200); assert(broadcasts==1 and avatarReads==1 and coroutine.status(job)=='dead')
            received('Ally',{id=2})
            Open(); menus[2]:OnClick(2); assert(starts==2)
            menus[2]:OnClick(3); step(1210)
            assert(stamped[1]=='husky2' and broadcasts==1 and coroutine.status(job)=='dead')
            menus[2]:OnClick(2); step(1220)
            assert(not stamped[2] and broadcasts==1 and coroutine.status(job)=='dead')
        """)

    def test_husky_assignment_is_separate_from_drunk_husky(self):
        self.lua.execute("""
            mappings.ally='husky'; Start()
            Open(); assert(menus[2].selected==3)
            menus[2]:OnClick(4); assert(mappings.ally=='husky_face')
            Open(); assert(menus[4].selected==4)
            received('Ally',{id=2}); step(1200)
            assert(stamped[1]=='husky_face2')
        """)

    def test_unmapped_and_removed_assignments_do_not_poll(self):
        self.lua.execute("""
            Start(); assert(starts==0)
            Open(); menus[2]:OnClick(2); step(1200)
            menus[2]:OnClick(1); UnitData[2]={}; step(1300)
            assert(coroutine.status(job)=='dead' and lookups==0 and not stamped[1])
        """)

    def test_ally_discovery_is_throttled_and_checks_reported_id(self):
        self.lua.execute("""
            mappings.ally='mc'; Start()
            UnitData[3]={}; step(1200); step(1210); assert(lookups==1 and not stamped[1])
            received('Ally',{id=3}); step(1220); assert(not stamped[1])
            UnitData={[2]={}}; step(1300)
            assert(stamped[1]=='mc2' and coroutine.status(job)=='dead')
        """)

    def test_enemy_requires_hover_and_skips_allied_lookup(self):
        self.lua.execute("""
            mappings.enemy='mc'; Start(); UnitData[3]={}; step(1200)
            assert(lookups==0 and not stamped[1])
            hover=units[3]; step(1210)
            assert(stamped[1]=='mc3' and coroutine.status(job)=='dead')
        """)


if __name__=='__main__': unittest.main()
