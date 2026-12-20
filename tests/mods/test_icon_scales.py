from pathlib import Path
import re
import unittest

from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[2]
MOD = ROOT / 'mods/Microchip-Icon-Mod'


class IconScaleTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute((MOD / 'modules/catalog.lua').read_text())
        self.lua.execute('''
            saved = {}; calls = 0; writes = 0; accepted = true
            options = {strat_icon_scale=1, other='keep'}; optionWrites=0
            function GetCurrentKeyMap() return keyMap or {} end
            function IN_AddKeyMapTable(keys) shortcut=keys['Ctrl-Shift-I'] end
            function import(path)
                if string.find(path, 'catalog.lua', 1, true) then return {Icons=Icons} end
                return {
                    GetFromCurrentProfile=function(key) if key=='options' then return options end; return saved end,
                    GetOption=function(key) return options[key] end,
                    SetOption=function(key, value)
                        assert(key=='strat_icon_scale')
                        if noProfile then return end
                        optionWrites=optionWrites+1; options[key]=value
                    end,
                    SetToCurrentProfile=function(key, value) if noProfile then return end; saved=value; writes=writes+1 end
                }
            end
            function SavePreferences() disk = saved end
            function ScfaUi_ShapeScale() error('Engine detection must not change UI scaling') end
            function SetStrategicIconScales(value)
                calls=calls+1; payload=value; return accepted
            end
        ''')
        self.lua.execute((MOD / 'modules/scales.lua').read_text())

    def test_apply_updates_all_states_as_one_set_and_persists(self):
        self.lua.execute("draft=Load(); draft.icon_bomber3_directfire='200'; ok=Apply(draft,true)")
        self.assertTrue(self.lua.globals().ok)
        self.assertEqual(self.lua.eval('calls'), 1)
        self.assertEqual(self.lua.eval('writes'), 1)
        self.assertEqual(self.lua.eval('saved.icon_bomber3_directfire'), 200)
        self.assertEqual(self.lua.eval("payload['/mods/Microchip-Icon-Mod/custom-strategic-icons/icon_bomber3_directfire']"), 200)
        self.assertEqual(self.lua.eval('saved.icon_fighter1_intel'), 100)

    def test_applied_sizes_and_reset_survive_a_new_session(self):
        for percent in (175, 100):
            self.lua.execute(f'assert(Apply({{icon_bomber3_directfire={percent}}}, true))')
            stored = dict(self.lua.globals().disk)
            session = IconScaleTests()
            session.setUp()
            session.lua.globals().saved = session.lua.table_from(stored)
            session.lua.execute('''
                function OnFirstUpdate() ready = true end
                function import(path) return _G end
                function WARN(msg) error(msg) end
                local bind = SetStrategicIconScales
                function SetStrategicIconScales(value) assert(ready); return bind(value) end
            ''')
            session.lua.execute((MOD / 'hook/lua/ui/game/gamemain.lua').read_text())
            session.lua.execute('OnFirstUpdate()')
            self.assertEqual(session.lua.eval('calls'), 1)
            self.assertEqual(session.lua.eval('writes'), 0)
            self.assertIsNone(session.lua.globals().disk)
            key = '/mods/Microchip-Icon-Mod/custom-strategic-icons/icon_bomber3_directfire'
            self.assertEqual(session.lua.globals().payload[key], None if percent == 100 else percent)

    def test_failed_save_does_not_claim_success(self):
        self.lua.execute('function SavePreferences() error("write failed") end; ok=Apply(Load(),true)')
        self.assertFalse(self.lua.globals().ok)
        self.lua.execute('noProfile=true; saved=nil; function SavePreferences() end; ok=Apply(Load(),true)')
        self.assertFalse(self.lua.globals().ok)

    def test_invalid_edits_cannot_partially_apply_or_save(self):
        for value in ('', 'abc', '0', '401', '12.5', '-1', 'nan'):
            self.lua.globals().bad = value
            self.lua.execute('draft=Load(); draft.icon_fighter1_intel=bad; ok=Apply(draft,true)')
            self.assertFalse(self.lua.globals().ok, value)
        self.assertEqual(self.lua.eval('calls'), 0)
        self.assertEqual(self.lua.eval('writes'), 0)

    def test_engine_failure_or_missing_support_never_saves(self):
        self.lua.execute('accepted=false; ok=Apply(Load(),true)')
        self.assertFalse(self.lua.globals().ok)
        self.lua.execute('SetStrategicIconScales=nil; ok=Apply(Load(),true)')
        self.assertFalse(self.lua.globals().ok)
        self.assertEqual(self.lua.eval('writes'), 0)

    def test_game_cfunction_type_is_accepted(self):
        self.lua.execute('''
            local native=SetStrategicIconScales
            local originalType=type
            type=function(value)
                if value==native or value==ScfaUi_ShapeScale then return 'cfunction' end
                return originalType(value)
            end
            ok=Apply(Load(),false)
        ''')
        self.assertTrue(self.lua.globals().ok)

    def test_reset_clears_existing_engine_overrides(self):
        self.lua.execute('draft=Load(); draft.icon_fighter3_intel=400; Apply(draft,true); Apply({},true)')
        self.assertIsNone(self.lua.eval('next(payload)'))
        self.assertEqual(self.lua.eval('saved.icon_fighter3_intel'), 100)

    def test_startup_restore_does_not_write_preferences(self):
        self.lua.execute('saved={icon_fighter1_intel=125,icon_bomber3_directfire=200}; Apply(Load(),false)')
        self.assertEqual(self.lua.eval('writes'), 0)
        self.assertEqual(self.lua.eval("payload['/mods/Microchip-Icon-Mod/custom-strategic-icons/icon_fighter1_intel']"), 125)

    def test_catalog_covers_every_texture_set_and_all_four_states(self):
        keys = re.findall(r'key = "([^"]+)"', (MOD / 'modules/catalog.lua').read_text())
        icons = MOD / 'custom-strategic-icons'
        self.assertEqual(set(keys), {p.name[:-9] for p in icons.glob('*_rest.dds')})
        self.assertEqual(len(keys), len(set(keys)))
        for key in keys:
            for state in ('rest', 'over', 'selected', 'selectedover'):
                self.assertTrue((icons / f'{key}_{state}.dds').is_file(), (key, state))

    def open_panel(self):
        self.lua.execute('''
            local oldImport=import
            buttons={}; edits={}; objects={}
            local function control()
                local c={text='',HandleEvent=function() return false end}
                for _,key in ipairs({'Width','Height'}) do c[key]={Set=function() end} end
                function c:SetText(text) self.text=text; if self.OnTextChanged then self:OnTextChanged(text) end end
                function c:GetText() return self.text end
                function c:SetColor() end
                function c:SetSolidColor() end
                function c:SetTexture(path) self.texture=path end
                function c:DisableHitTest() end
                function c:Show() self.hidden=false end
                function c:Hide() self.hidden=true end
                table.insert(objects,c)
                return c
            end
            local ui={bodyFont='Arial',SetupEditStd=function() end}
            function ui.CreateText(parent,text) local c=control(); c:SetText(text); return c end
            function ui.CreateButtonWithDropshadow(parent,path,label)
                local c=control(); buttons[label]=c; return c
            end
            function ui.CreateVertScrollbarFor(target) scrollTarget=target; return control() end
            function import(path)
                if string.find(path,'catalog.lua',1,true) then return {Icons=Icons} end
                if string.find(path,'scales.lua',1,true) then return _G end
                if string.find(path,'uiutil.lua',1,true) then return ui end
                if string.find(path,'layouthelpers.lua',1,true) then return {ScaleNumber=function(n) return n end,AtLeftTopIn=function(c,p,x,y) c.x=x; c.y=y end} end
                if string.find(path,'group.lua',1,true) then return {Group=control} end
                if string.find(path,'bitmap.lua',1,true) then return {Bitmap=control} end
                if string.find(path,'edit.lua',1,true) then return {Edit=function() local c=control(); table.insert(edits,c); return c end} end
                if string.find(path,'popup.lua',1,true) then return {Popup=function()
                    local c=control(); c.OnClosed=function() end
                    function c:Close() self:OnClosed(); self.destroyed=true end
                    return c
                end} end
                return oldImport(path)
            end
            function GetFrame() return control() end
            function IsDestroyed(c) return not c or c.destroyed end
        ''')
        self.lua.execute((MOD / 'modules/panel.lua').read_text())
        self.lua.execute('panel=Open(GetFrame())')

    def test_individual_controls_require_faf_re_even_if_a_scaling_function_exists(self):
        self.lua.execute('ScfaUi_ShapeScale=nil; saved.icon_tempest=175')
        self.open_panel()
        self.assertEqual(self.lua.eval('#edits'), 1)
        self.assertIsNotNone(self.lua.eval("buttons['150%']"))
        self.lua.execute('''
            ok, message=Apply({icon_tempest=250},true)
            function OnFirstUpdate() end
            function import(path) return _G end
            function WARN(message) error(message) end
        ''')
        self.assertFalse(self.lua.globals().ok)
        self.assertIn('FAF-RE', self.lua.globals().message)
        self.lua.execute((MOD / 'hook/lua/ui/game/gamemain.lua').read_text())
        self.lua.execute('OnFirstUpdate()')
        self.assertEqual(self.lua.eval('calls + writes + optionWrites'), 0)
        self.assertEqual(self.lua.eval('saved.icon_tempest'), 175)

    def test_faf_re_without_individual_scaling_uses_global_presets(self):
        self.lua.execute('SetStrategicIconScales=nil')
        self.open_panel()
        self.assertEqual(self.lua.eval('#edits'), 1)
        self.lua.execute("buttons['200%'].OnClick(); buttons.Apply.OnClick()")
        self.assertEqual(self.lua.eval('options.strat_icon_scale'), 2)
        self.assertEqual(self.lua.eval('calls + writes'), 0)

    def test_classic_startup_keeps_custom_profile_and_user_bindings(self):
        self.lua.execute('''
            ScfaUi_ShapeScale=nil; SetStrategicIconScales=nil
            saved.icon_bomber3_directfire=175
            options.strat_icon_scale=1.5
            function OnFirstUpdate() return 'ready' end
            function import(path) return _G end
            function WARN(message) error(message) end
            keyMap={['Ctrl-Shift-I']='occupied'}
        ''')
        self.lua.execute((MOD / 'hook/lua/ui/game/gamemain.lua').read_text())
        self.assertEqual(self.lua.eval('OnFirstUpdate()'), 'ready')
        self.assertIsNone(self.lua.globals().shortcut)
        self.lua.execute('keyMap={}; OnFirstUpdate()')
        self.assertIn('Microchip-Icon-Mod/modules/panel.lua', self.lua.eval('shortcut.action'))
        self.assertEqual(self.lua.eval('saved.icon_bomber3_directfire'), 175)
        self.assertEqual(self.lua.eval('options.strat_icon_scale'), 1.5)
        self.assertEqual(self.lua.eval('optionWrites + calls + writes'), 0)

    def test_classic_presets_use_faf_options_and_preserve_individual_sizes(self):
        self.lua.execute('ScfaUi_ShapeScale=nil; SetStrategicIconScales=nil; saved.icon_tempest=175; options.strat_icon_scale=2')
        self.open_panel()
        self.assertEqual(self.lua.eval('#edits'), 1)  # search only
        self.lua.execute("edits[1]:SetText('Battleship'); buttons.Apply.OnClick()")
        self.assertEqual(self.lua.eval('options.strat_icon_scale'), 2)
        self.lua.execute("buttons['150%'].OnClick()")
        self.assertEqual(self.lua.eval('options.strat_icon_scale'), 2)
        self.lua.execute('buttons.Apply.OnClick()')
        self.assertEqual(self.lua.eval('options.strat_icon_scale'), 1.5)
        self.lua.execute("buttons['Reset Defaults'].OnClick(); buttons.Close.OnClick()")
        self.assertEqual(self.lua.eval('options.strat_icon_scale'), 1.5)
        self.lua.execute("Open(GetFrame()); buttons['Reset Defaults'].OnClick(); buttons.Apply.OnClick()")
        self.assertEqual(self.lua.eval('options.strat_icon_scale'), 1)
        self.assertEqual(self.lua.eval('options.other'), 'keep')
        self.assertEqual(self.lua.eval('saved.icon_tempest'), 175)
        self.assertEqual(self.lua.eval('calls + writes'), 0)

    def test_classic_rejects_invalid_presets_and_failed_saves(self):
        self.lua.execute('SetStrategicIconScales=nil; ok=ApplyGlobal(175)')
        self.assertFalse(self.lua.globals().ok)
        self.assertEqual(self.lua.eval('optionWrites'), 0)
        self.lua.execute('noProfile=true; ok=ApplyGlobal(200)')
        self.assertFalse(self.lua.globals().ok)

    def test_unit_search_groups_shared_icons(self):
        self.open_panel()
        count = self.lua.eval('''function(query)
            edits[1]:SetText(query)
            local _, total = scrollTarget:GetScrollValues(nil)
            return total
        end''')
        for query, expected in [('DD', 1), ('Salem', 1), ('UEF Salem', 0),
                                ('BB', 2), ('Battleship', 2), ('UEF Battleship', 1),
                                ('Galaxy', 1), ('Tempest', 1)]:
            with self.subTest(query=query):
                self.assertEqual(count(query), expected)
        for query in ('T2 Navy', 'AA', 'ASF', 'Strat', 'Mex', 'Pgen', 'Intie'):
            self.assertGreater(count(query), 0, query)

    def test_battleship_and_tempest_have_separate_sizes(self):
        self.open_panel()
        self.lua.execute('''
            edits[1]:SetText('Galaxy')
            edits[2]:SetText('170')
            for _, c in ipairs(objects) do
                if c.x == 611 and c.y == 19 then c:HandleEvent({Type='ButtonPress'}) end
            end
            edits[1]:SetText('Tempest')
            edits[2]:SetText('225')
            buttons.Apply.OnClick()
        ''')
        self.assertEqual(self.lua.eval('saved.icon_ship3_directfire'), 175)
        self.assertEqual(self.lua.eval('saved.icon_tempest'), 225)

    def test_search_edit_apply_uses_visible_icon_key(self):
        self.open_panel()
        self.lua.execute("edits[1]:SetText('Strategic Bomber'); edits[2]:SetText('175'); buttons.Apply.OnClick()")
        self.assertEqual(self.lua.eval('saved.icon_bomber3_directfire'), 175)

    def test_scroll_keeps_unapplied_edits(self):
        self.open_panel()
        self.lua.execute("edits[2]:SetText('150'); scrollTarget:ScrollSetTop(nil,30); scrollTarget:ScrollSetTop(nil,0)")
        self.assertEqual(self.lua.eval('edits[2]:GetText()'), '150')
        self.assertEqual(self.lua.eval('calls'), 0)

    def test_close_discards_pending_changes(self):
        self.open_panel()
        self.lua.execute("edits[2]:SetText('250'); buttons.Close.OnClick()")
        self.assertEqual(self.lua.eval('calls'), 0)
        self.assertEqual(self.lua.eval('writes'), 0)

    def test_reset_is_pending_until_apply(self):
        self.lua.execute('saved={icon_bomber3_directfire=200}')
        self.open_panel()
        self.lua.execute("buttons['Reset Defaults'].OnClick()")
        self.assertEqual(self.lua.eval('saved.icon_bomber3_directfire'), 200)
        self.lua.execute('buttons.Apply.OnClick()')
        self.assertEqual(self.lua.eval('saved.icon_bomber3_directfire'), 100)


if __name__ == '__main__':
    unittest.main()
