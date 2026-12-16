"""Regression fixtures for the engine's launch/observation/result contract."""
import csv
import io
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

import native
import pilot_trace

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / ".deps"))
from lupa.lua53 import LuaRuntime


SEED = 166296294
START = """[INFO] - Lua Debug: [PilotLab] ready 34
[INFO] - Lua Debug: [PilotLab] bootstrap d6 true
[INFO] - Lua Debug: [PilotLab] launch 3 2 685844302
[INFO] - RNG Start Seed: E6HF TN89 (685844302) [New, 1]
[INFO] - Level::Init m_Stage 1, m_StageType 0 Seed 808625083
[INFO] - Lua Debug: [PilotLab] begin 3 685844302 2
[INFO] - Lua Debug: [PilotLab] loadout 3 685844302 34 1 true
[INFO] - Lua Debug: [PilotLab] profile 1
[INFO] - Lua Debug: [PilotLab] digest 1 1662676
[INFO] - Lua Debug: [PilotLab] frame 1 1 84 320 380 2 0 Treasure
"""
WIN = """[INFO] - Lua Debug: [PilotLab] frame 21781 11 111 320 280 4 2 Combat
[INFO] - Lua Debug: [PilotLab] boss Chest 111
[INFO] - Lua Debug: [PilotLab] result 685844302 win 21861 Chest
"""


def first(text):
    return native.results(text.splitlines(), SEED)[0]


class NativeTests(unittest.TestCase):
    def test_inventory_requests_and_names(self):
        request = "[Cellar Pilot] Request Item 34 / damage\n"
        row = first(START + request * 2 + WIN + request)
        self.assertEqual(row["requests"], 2)
        self.assertEqual(native._cell(row, "name"), "犹大")
        self.assertEqual(native._cell(row, "actions"), "Item 34 / damage ×2")
        self.assertEqual(len(native.NAMES), 34)

    def test_compare_real_lua_recorder(self):
        lua = LuaRuntime(unpack_returned_tuples=True)
        lua.globals().file = (HERE.parent / "cellar_pilot/trace.lua").as_posix()
        lua.execute("""
            local t=dofile(file)
            local p={Position={X=10,Y=15},GetHearts=function() return 2 end,GetSoulHearts=function() return 2 end,
                GetActiveItem=function() return 34 end,GetPlayerType=function() return 3 end}
            local game={Difficulty=1,GetStartSeed=function() return 82 end,GetFrameCount=function() return 1 end,
                GetStage=function() return 1 end,GetCurrentRoomIndex=function() return 84 end}
            function game:GetSeeds() return self end
            function game:GetLevel() return self end
            function record(turn,shift)
                local events={}
                Isaac={GetPlayer=function() return p end,DebugString=function(s) table.insert(events,s) end}
                for i=1,93 do
                    p.Position.X=i+shift
                    t.step(game,{[1]=true,[9]=i==turn},"Chest")
                end
                t.close()
                return table.concat(events,"\\n")
            end
        """)
        record = lua.globals().record
        def compare(other):
            with patch.object(Path, "open", side_effect=[io.StringIO(record(91, 0)), io.StringIO(other)]):
                return pilot_trace.compare("reference", "batch", 82)
        self.assertEqual(compare(record(91, 0))["checked_through"], 93)
        self.assertEqual(compare(record(92, 0))["frame"], 91)
        self.assertEqual(compare(record(91, 1))["by"], 90)
        with self.assertRaises(ValueError):
            compare(record(91, 0).replace("82 90 ", "82 89 "))

    def test_matrix_order_and_seed_assignment(self):
        jobs = native.matrix(SEED)
        self.assertEqual(len(jobs), 374)
        self.assertEqual(len({(p, i) for p, i, s in jobs}), 374)
        self.assertEqual(len({s for p, i, s in jobs}), 374)
        self.assertEqual({p for p, i, s in jobs[:34]}, set(native.PLAYERS))
        self.assertEqual(jobs[0], (3, 2, 685844302))
        self.assertEqual(jobs[33], (7, 5, 315835462))
        self.assertEqual(jobs[-1], (37, 6, 1608473415))
        self.assertEqual(native.queue(jobs[:1], 32), "local queue={updates=32,\n{3,2,685844302}}\n")
        with self.assertRaises(ValueError):
            native.queue([(3, 1, 123)])

    def test_verified_win(self):
        with patch("pathlib.Path.open", return_value=io.StringIO(START + WIN)):
            report = native.report("engine.log", SEED)
        self.assertEqual((report["won"], report["pending"], report["diagnostic"]), (1, 373, 0))
        row, = report["attempts"]
        self.assertEqual(row["active_item"], 34)
        self.assertTrue(row["unlocked_29"])
        self.assertEqual(row["seed_code"], "E6HF TN89")
        self.assertEqual((row["deepest"], row["seconds"]), (11, 728.7))

    def test_no_assumed_wins(self):
        for old, new, issue in [
            ("profile 1", "profile 0", "profile"),
            ("profile 1", "", "profile"),
            ("profile 1", "profile 0\n[PilotLab] profile 1", "slot-changed"),
            ("34 1 true", "34 1 false", "profile"),
            ("34 1 true", "34 0 true", "loadout-mismatch"),
            ("loadout 3", "loadout 0", "loadout-mismatch"),
            ("loadout 3 685844302", "loadout 3 99", "loadout-mismatch"),
            ("loadout 3 685844302 34 1 true", "loadout 0 d6 false", "invalid-loadout"),
            ("loadout 3 685844302 34 1 true", "", "no-loadout"),
            ("begin 3 685844302 2", "begin 3 685844302 4", "job-mismatch"),
            ("result 685844302", "result 123", "seed-mismatch"),
            ("(685844302)", "(123)", "seed-mismatch"),
            ("boss Chest 111", "", "no-boss"),
            ("boss Chest 111", "boss Mega 111", "wrong-boss"),
            ("21861 Chest", "21861 Dark", "wrong-boss"),
            ("21861 Chest", "2000 Chest", "invalid-result"),
        ]:
            with self.subTest(old=old, new=new):
                row = first((START + WIN).replace(old, new))
                self.assertNotEqual(row["result"], "win")
                self.assertTrue(row["diagnostic"])
                self.assertIn(issue, row["issues"])

    def test_greedier_and_negative_room_index(self):
        log = """[PilotLab] begin 32 767903702 12
[PilotLab] profile 1
[PilotLab] loadout 32 767903702 0 3 true
[PilotLab] frame 7601 7 -5 300 280 0 2 Combat
[PilotLab] boss Greed -5
[PilotLab] result 767903702 win 7777 Greed"""
        self.assertEqual(native.results(log.splitlines(), SEED)[21]["result"], "win")
        normal = log.replace("0 3 true", "0 1 true")
        self.assertEqual(native.results(normal.splitlines(), SEED)[21]["result"], "mismatch")

    def test_interrupted_stream_and_retry(self):
        self.assertEqual(first(START)["result"], "running")
        self.assertEqual(first(START + "[PilotLab] abort mismatch")["result"], "interrupted")
        row = first(START + WIN + START.replace("profile 1", "") + WIN.replace("boss Chest 111", ""))
        self.assertEqual((row["result"], row["attempts"]), ("unverified", 2))
        self.assertNotIn("slot", row)
        self.assertNotIn("boss", row)
        other = START + "[PilotLab] begin 3 123 2\n" + WIN
        self.assertEqual(first(other)["result"], "interrupted")

    def test_diagnostic_death_and_csv(self):
        trace = START.replace("profile 1", "") + """[INFO] - Level::Init m_Stage 6, m_StageType 0 Seed 450
[PilotLab] frame 1261 4 43 723 250 1 0 Clear poop
[INFO] - Game Over. Killed by (4.4) spawned by (0.0) damage flags (1073741828)
[PilotLab] result 685844302 death 4867 -
[PilotLab] begin 31 1090155198 6
[PilotLab] loadout 31 1090155198 0 1 false
[PilotLab] result 1090155198 timeout 21426 -
[PilotLab] begin 23 920674456 11
"""
        rows = native.results(trace.splitlines(), SEED)
        report = native.summary(rows)
        self.assertEqual((report["completed"], report["running"], report["diagnostic"]), (2, 1, 3))
        self.assertEqual((rows[0]["result"], rows[1]["result"]), ("death", "timeout"))
        self.assertEqual((rows[0]["deepest"], rows[0]["stage"]), (6, 4))
        self.assertEqual((rows[0]["killer"], rows[0]["damage_flags"]), ("4.4", 1073741828))
        self.assertNotIn("killer", rows[1])
        output = io.StringIO()
        native.write_csv(output, rows)
        data = list(csv.DictReader(io.StringIO(output.getvalue())))
        self.assertEqual(len(data), 374)
        self.assertEqual(data[0]["最后采样动作"], "Clear poop")
        self.assertEqual(data[0]["仅诊断"], "是")
        self.assertEqual(data[1]["本次结果"], "超时")
        self.assertEqual(data[-1]["本次结果"], "未开始")


class EngineTests(unittest.TestCase):
    """Exercise the private driver with a synthetic menu and no game process."""

    def engine(self, menu=True):
        lua = LuaRuntime()
        lua.execute("""
            REPENTOGON=true
            MainMenuType={TITLE=1,SAVES=2,GAME=3}
            ModCallbacks=setmetatable({},{__index=function(_,k) return k end})
            InputHook={IS_ACTION_TRIGGERED=1}
            ButtonAction={ACTION_MENUCONFIRM=14}
            EntityType=setmetatable({},{__index=function(_,k) return k end})
            Difficulty={DIFFICULTY_HARD=1,DIFFICULTY_GREEDIER=3}
            RoomType={ROOM_BOSSRUSH=17}
            Routes={names={[5]="Rush"}}
            events,cb={},{}
            mod={AddCallback=function(_,key,f) cb[key]=f end}
            local vec={
                __add=function(a,b) return Vector(a.X+b.X,a.Y+b.Y) end,
                __sub=function(a,b) return Vector(a.X-b.X,a.Y-b.Y) end
            }
            function Vector(x,y) return setmetatable({X=x,Y=y},vec) end
            menu,view,del,selection,unlocked=1,Vector(10,45),false,0,true
            MenuManager={
                GetActiveMenu=function() return menu end,
                SetActiveMenu=function(n) menu=n end,
                GetViewPosition=function() return view end,
                SetViewPosition=function(v) view=v end,
            }
            SaveMenu={IsDeleteActive=function() return del end,GetSelectedElement=function() return selection end}
            local player={Position=Vector(80,160),GetPlayerType=function() return 1 end,
                GetActiveItem=function() return 45 end,GetHearts=function() return 8 end,
                GetSoulHearts=function() return 0 end,IsDead=function() return false end}
            game={Difficulty=1,GetStartSeed=function() return 2063228875 end}
            for _,k in ipairs({"GetLevel","GetRoom","GetSeeds"}) do game[k]=function() return game end end
            function game:IsGreedMode() return false end
            function game:GetCurrentRoomIndex() return -5 end
            function game:GetStage() return 6 end
            function game:IsClear() return true end
            function game:GetType() return 17 end
            function game:GetGridIndex() return cell end
            cell,held,progress,status=1,{},{},"Collect"
            function reset() end
            function audit(_,route) return "audit "..route end
            Isaac={
                GetPlayer=function() return player end,
                DebugString=function(s) table.insert(events,s) end,
                GetPersistentGameData=function() return {Unlocked=function(_,id) return id==29 and unlocked end} end,
                WorldToMenuPosition=function(n,v) return Vector(20-30*n,40-70*n) end,
                StartNewGame=function(id,_,diff,seed,custom)
                    assert(id==1 and diff==1 and seed==2063228875 and custom)
                    started=true
                end
            }
            function render(n) for i=1,n do cb.MC_MAIN_MENU_RENDER() end end
            function update(n) for i=1,n do cb.MC_POST_UPDATE() end end
            function input() return cb.MC_MENU_INPUT_ACTION(nil,nil,1,14) end
        """)
        script = native.queue([(1, 5, 2063228875)]) + "\n"
        if menu:
            script += "queue.menuSlot1=true\n"
        lua.execute(script + (HERE / "engine.lua").read_text(encoding="utf-8"))
        return lua

    def test_save_menu_one_shot_and_rush(self):
        lua = self.engine()
        lua.execute("""
            cb.MC_POST_SAVESLOT_LOAD(nil,1,false,1)
            cb.MC_POST_SAVESLOT_LOAD(nil,1,false,0)
            render(179)
            assert(menu==2 and view.X==40 and view.Y==115 and not input())
            render(1)
            assert(not cb.MC_MENU_INPUT_ACTION(nil,nil,0,14))
            assert(not cb.MC_MENU_INPUT_ACTION(nil,nil,1,15))
            assert(input() and not input())
            menu=3
            render(45)
            assert(not started)
            cb.MC_POST_SAVESLOT_LOAD(nil,1,true,1)
            render(30)
            assert(started)
            cb.MC_POST_GAME_STARTED(nil,false)
            ActiveSlot={SLOT_PRIMARY=0,SLOT_POCKET=2}
            owner=Isaac.GetPlayer(0)
            function GetPtrHash(e) return e end
            request={source="Item",id=45}
            cb.MC_USE_ITEM(nil,45,nil,{},0,0)
            cb.MC_USE_ITEM(nil,45,nil,owner,0,2)
            cb.MC_USE_ITEM(nil,45,nil,owner,0,0)
            cb.MC_USE_ITEM(nil,45,nil,owner,0,0)
            request={source="Pill",id=3}
            cb.MC_USE_PILL(nil,12,owner)
            update(100)
            progress.rush=true
            update(1)
        """)
        events = list(lua.globals().events.values())
        self.assertIn("[PilotLab] audit Rush", events)
        attempt, = native.summary(native.results(events, SEED))["attempts"]
        self.assertEqual(attempt["callbacks"], {"Item 45": 1, "Pill 3 → 12": 1})
        self.assertIn("[PilotLab] boss Rush -5", events)
        self.assertEqual(native.summary(native.results(events, SEED))["won"], 1)

    def test_never_confirm_unsafe_selection(self):
        for change in ("del=true", "selection=2", "menu=4"):
            with self.subTest(change=change):
                lua = self.engine()
                lua.execute("render(180)\n" + change + "\nassert(not input() and not started)")
                self.assertIn("abort", list(lua.globals().events.values())[-1])

    def test_slot_must_match_after_confirmation(self):
        for change in ("cb.MC_POST_SAVESLOT_LOAD(nil,1,true,0)",
                       "cb.MC_POST_SAVESLOT_LOAD(nil,1,false,1)",
                       "cb.MC_POST_SAVESLOT_LOAD(nil,1,true,1) unlocked=false"):
            with self.subTest(change=change):
                lua = self.engine()
                lua.execute("render(180) assert(input()) menu=3\n" + change + "\nrender(31) assert(not started)")
                self.assertIn("abort", list(lua.globals().events.values())[-1])

    def test_diagnostic_bootstrap_and_stuck_timer(self):
        lua = self.engine(menu=False)
        lua.execute("""
            cb.MC_POST_SAVESLOT_LOAD(nil,1,false,0)
            cb.MC_POST_GAME_STARTED(nil,false)
            cb.MC_POST_RENDER()
            assert(started)
            cb.MC_POST_GAME_STARTED(nil,false)
            goalKey="coin"
            update(1000)
            cell=2
            update(1000)
            goalKey="key"
            update(1000)
            assert(not events[#events]:find("finish"))
            for n=1,90 do
                goalKey=n%2==0 and "coin" or "key"
                cell=n%2+1
                update(1)
            end
        """)
        row, = native.summary(native.results(lua.globals().events.values(), SEED))["attempts"]
        self.assertEqual(row["result"], "stuck")
        self.assertEqual(row["frames"], 3052)
        self.assertTrue(row["diagnostic"])

    def test_preview_cannot_validate_a_bootstrap_win(self):
        lua = self.engine(menu=False)
        lua.execute("""
            cb.MC_POST_SAVESLOT_LOAD(nil,1,false,1)
            cb.MC_POST_GAME_STARTED(nil,false)
            cb.MC_POST_RENDER()
            cb.MC_POST_GAME_STARTED(nil,false)
            update(10)
            progress.rush=true
            update(1)
        """)
        row, = native.summary(native.results(lua.globals().events.values(), SEED))["attempts"]
        self.assertEqual(row["slot"], 1)
        self.assertEqual(row["result"], "unverified")
        self.assertFalse(row["aligned"])


if __name__ == "__main__":
    unittest.main()
