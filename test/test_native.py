"""Regression fixtures for the engine's launch/observation/result contract."""
import csv
import io
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

import native
import pilot_trace
import save_fixture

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
[INFO] - Lua Debug: [PilotLab] fixture dead-god 51
[INFO] - Lua Debug: [PilotLab] digest 1 1662676
[INFO] - Lua Debug: [PilotLab] frame 1 1 84 320 380 2 0 Treasure
"""
WIN = """[INFO] - Lua Debug: [PilotLab] frame 21781 11 111 320 280 4 2 Combat
[INFO] - Lua Debug: [PilotLab] boss Chest 111
[INFO] - Lua Debug: [PilotLab] frame 21861 11 111 320 280 4 2 Collect
[INFO] - Lua Debug: [PilotLab] final Chest 111 11 21861 102.1 clear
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
        # Toggling F8 twice must not discard the segment before the fault.
        self.assertEqual(compare(record(91, 0) + "\n" + record(92, 0))["checked_through"], 93)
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

    def test_resume_after_crash(self):
        crash = START + WIN + "[PilotLab] launch 31 6 1090155198\n"
        rows = native.results(crash.splitlines(), SEED)
        self.assertEqual(native.resume_index(rows, 0, 374), 1)
        self.assertEqual(native.resume_index(rows, 1, 374), 1)
        with self.assertRaises(ValueError):
            native.resume_index(rows, 2, 374)
        rows[0]["diagnostic"] = True
        with self.assertRaises(ValueError):
            native.resume_index(rows, 0, 374)

    def test_no_assumed_wins(self):
        for old, new, issue in [
            ("profile 1", "profile 0", "profile"),
            ("profile 1", "", "profile"),
            ("fixture dead-god 51", "", "profile"),
            ("fixture dead-god 51", "fixture dead-god 50", "invalid-fixture"),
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
            ("final Chest", "final Mega", "invalid-final"),
            ("102.1 clear", "102.2 clear", "invalid-final"),
            ("102.1 clear", "102.1 ending", "invalid-final"),
            ("final Chest 111", "final Chest 110", "invalid-final"),
            ("21861 102.1", "21860 102.1", "invalid-final"),
            ("final Chest 111 11 21861 102.1 clear", "", "missing-final"),
            ("result 685844302 win 21861", "result 685844302 win 21862", "invalid-final"),
            ("21861 Chest", "21861 Dark", "wrong-boss"),
            ("21861 Chest", "2000 Chest", "invalid-result"),
        ]:
            with self.subTest(old=old, new=new):
                row = first((START + WIN).replace(old, new))
                self.assertNotEqual(row["result"], "win")
                self.assertTrue(row["diagnostic"])
                self.assertIn(issue, row["issues"])

    def test_greedier_and_wrong_room(self):
        log = """[PilotLab] begin 32 767903702 12
[PilotLab] profile 1
[PilotLab] fixture dead-god 51
[PilotLab] loadout 32 767903702 0 3 true
[PilotLab] frame 7777 7 56 300 280 0 2 Combat
[PilotLab] boss Greed 56
[PilotLab] final Greed 56 7 7777 406.1 clear
[PilotLab] result 767903702 win 7777 Greed"""
        self.assertEqual(native.results(log.splitlines(), SEED)[21]["result"], "win")
        normal = log.replace("0 3 true", "0 1 true")
        self.assertEqual(native.results(normal.splitlines(), SEED)[21]["result"], "mismatch")
        bad = log.replace(" 56 ", " -5 ").replace("Greed 56", "Greed -5")
        self.assertEqual(native.results(bad.splitlines(), SEED)[21]["result"], "unverified")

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

    def engine(self, menu=True, job=(1, 5, 2063228875), reference=None, local_keys=False):
        lua = LuaRuntime()
        lua.globals().actor, lua.globals().route, lua.globals().seed = job
        lua.execute("""
            REPENTOGON=true
            MainMenuType={TITLE=1,SAVES=2,GAME=3}
            ModCallbacks=setmetatable({},{__index=function(_,k) return k end})
            InputHook={IS_ACTION_PRESSED=0,IS_ACTION_TRIGGERED=1,GET_ACTION_VALUE=2}
            ButtonAction={ACTION_MENUCONFIRM=14}
            EntityType={ENTITY_ISAAC=102,ENTITY_SATAN=84,ENTITY_THE_LAMB=273,ENTITY_MEGA_SATAN_2=275,
                ENTITY_HUSH=407,ENTITY_MOTHER=912,ENTITY_BEAST=951,ENTITY_DELIRIUM=412,ENTITY_ULTRA_GREED=406}
            GridRooms={ROOM_BOSSRUSH_IDX=-5,ROOM_MEGA_SATAN_IDX=-7,ROOM_BLUE_WOOM_IDX=-8,
                ROOM_THE_VOID_IDX=-9,ROOM_SECRET_EXIT_IDX=-10,ROOM_MIRROR_IDX=-100,ROOM_MINESHAFT_IDX=-101}
            LevelStage={STAGE3_1=5,STAGE3_2=6,STAGE4_1=7,STAGE4_2=8,STAGE4_3=9,STAGE5=10,
                STAGE6=11,STAGE7=12,STAGE8=13,STAGE7_GREED=7}
            StageType={STAGETYPE_REPENTANCE=4}
            CompletionType={ISAAC=1,SATAN=2,BOSS_RUSH=3,BLUE_BABY=4,LAMB=5,MEGA_SATAN=6,
                ULTRA_GREED=7,HUSH=9,ULTRA_GREEDIER=11,DELIRIUM=12,MOTHER=13,BEAST=14}
            GameStateFlag={STATE_BOSSRUSH_DONE=33}
            Difficulty={DIFFICULTY_HARD=1,DIFFICULTY_GREEDIER=3}
            RoomType={ROOM_BOSSRUSH=17}
            events,cb={},{}
            mod={AddCallback=function(_,key,f) cb[key]=f end}
            Trace={close=function() flushed=true end}
            CallbackPriority={EARLY=-100}
            function mod:AddPriorityCallback(key,priority,f)
                assert(key=="MC_POST_UPDATE" and priority==-100)
                cb.early=f
            end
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
            local player={Position=Vector(80,160),GetPlayerType=function() return actor end,
                GetActiveItem=function() return 45 end,GetHearts=function() return 8 end,
                GetSoulHearts=function() return 0 end,IsDead=function() return dead end}
            game={Difficulty=route==12 and 3 or 1,GetStartSeed=function() return seed end}
            for _,k in ipairs({"GetLevel","GetRoom","GetSeeds"}) do game[k]=function() return game end end
            stage,room,clear,rush,dead=6,-5,true,false,false
            function Game() return game end
            function game:IsGreedMode() return route==12 end
            function game:GetCurrentRoomIndex() return room end
            function game:GetStage() return stage end
            function game:GetStageType() return route==8 and 4 or 0 end
            function game:IsClear() return clear end
            function game:GetStateFlag(id) return id==33 and rush end
            function game:GetType() return room==-5 and 17 or 5 end
            function game:GetGridIndex() return cell end
            cell,held,progress,status=1,{},{},"Collect"
            function reset() end
            function audit(_,route) return "audit "..route end
            Isaac={
                GetPlayer=function() return player end,
                DebugString=function(s) table.insert(events,s) end,
                GetPersistentGameData=function() return {Unlocked=function(_,id)
                    return id~=missingFlag and unlocked
                end} end,
                WorldToMenuPosition=function(n,v) return Vector(20-30*n,40-70*n) end,
                StartNewGame=function(id,_,diff,value,custom)
                    assert(id==actor and diff==game.Difficulty and value==seed and custom)
                    started=true
                end
            }
            function render(n) for i=1,n do cb.MC_MAIN_MENU_RENDER() end end
            tick=0
            function game:GetFrameCount() return tick end
            function update(n)
                for i=1,n do
                    tick=tick+1
                    if cb.early then cb.early() end
                    cb.MC_POST_UPDATE()
                end
            end
            function input() return cb.MC_MENU_INPUT_ACTION(nil,nil,1,14) end
            function begin()
                render(180) assert(input()) menu=3
                cb.MC_POST_SAVESLOT_LOAD(nil,1,true,1)
                render(30)
                cb.MC_POST_GAME_STARTED(nil,false)
                update(1)
            end
            function kill(kind,variant) cb.MC_POST_NPC_DEATH(nil,{Type=kind,Variant=variant}) end
        """)
        lua.globals().Routes = lua.execute((HERE.parent / "cellar_pilot/routes.lua").read_text(encoding="utf-8"))
        script = native.queue([] if reference else [job], reference=reference) + "\n"
        if menu:
            script += "queue.menuSlot1=true\n"
            if local_keys:
                script += "queue.localKeys=true\n"
            script += "queue.requiredUnlocks={" + ",".join(map(str, save_fixture.REQUIRED)) + "}\n"
        lua.execute(script + (HERE / "engine.lua").read_text(encoding="utf-8"))
        return lua

    def route_engine(self, route):
        job = next(job for job in native.matrix(SEED) if native.ROUTES[job[1]-2] == route)
        lua = self.engine(job=job)
        lua.globals().stage = native.FINALS[route][0][-1]
        lua.globals().room = {"Mega": -7, "Rush": -5}.get(route, 84)
        lua.execute("begin()")
        return lua

    def attempt(self, lua):
        events = lua.globals().events
        lines = [events[i] for i in range(1, len(events)+1)]
        row, = native.summary(native.results(lines, SEED))["attempts"]
        return row

    def test_final_form_and_completion_event(self):
        for route, (_, entity, code) in native.FINALS.items():
            if route == "Rush":
                continue
            kind, variant = map(int, entity.split("."))
            for source in (f"kill({kind},{variant})", f"cb.MC_POST_COMPLETION_EVENT(nil,{code})"):
                with self.subTest(route=route, source=source):
                    lua = self.route_engine(route)
                    lua.execute(source + " update(2) clear=false update(4)")
                    self.assertEqual(self.attempt(lua)["result"], "running")
                    lua.execute("clear=true update(3)")
                    self.assertEqual(self.attempt(lua)["result"], "win")

    def test_wrong_phase_and_location_do_not_count(self):
        for route, source in [
            ("Mega", "kill(274,0) kill(275,1) kill(275,2) room=84 kill(275,0)"),
            ("Chest", "kill(102,0) kill(102,2) stage=10 kill(102,1)"),
            ("Dark", "kill(273,1) stage=12 kill(273,0)"),
            ("Hush", "kill(102,2) kill(408,0) stage=8 kill(407,0)"),
            ("Void", "kill(102,0) kill(84,10) kill(273,0)"),
            ("Mother", "kill(912,0) kill(912,20) kill(912,100) stage=6 kill(912,10)"),
            ("Beast", "kill(951,1) kill(951,10) kill(951,30) kill(951,40)"),
            ("Isaac", "kill(102,1) stage=12 kill(102,0)"),
            ("Satan", "kill(84,0)"),
            ("Greed", "kill(406,0) cb.MC_POST_COMPLETION_EVENT(nil,7)"),
            ("Rush", "cb.MC_POST_COMPLETION_EVENT(nil,3) stage=10 rush=true"),
            ("Hush", "kill(407,0) cb.MC_POST_NEW_ROOM()"),
        ]:
            with self.subTest(route=route):
                lua = self.route_engine(route)
                lua.execute(source + " update(10)")
                row = self.attempt(lua)
                self.assertEqual(row["result"], "running")
                self.assertNotIn("proof", row)

    def test_live_route_progress_uses_final_phase_and_rush_flag(self):
        lua = self.engine()
        lua.execute("""
            function game:GetCurrentRoomDesc() return {SafeGridIndex=room} end
            progress={floor={}}
            function observe(c,enemies)
                clear=c
                Routes.observe(progress,game,game,enemies or {})
            end
            observe(false,{{kind=102,variant=0}})
            observe(true)
            assert(not progress.rush and not progress.defeated)
            rush=true
            observe(true)
            assert(progress.rush)
            stage,room=10,84
            observe(false,{{kind=84,variant=0}})
            observe(true)
            assert(not progress.defeated)
            observe(false,{{kind=84,variant=10}})
            room=85
            observe(true)
            room=84
            observe(true)
            assert(not progress.defeated)
            observe(false,{{kind=84,variant=10}})
            observe(true)
            assert(progress.defeated=="Satan")
        """)

    def test_cinematic_ending_requires_final_evidence_and_survival(self):
        for route in ("Mega", "Beast"):
            for outcome, expected in (("false", "win"), ("true", "death")):
                with self.subTest(route=route, outcome=outcome):
                    lua = self.route_engine(route)
                    code = native.FINALS[route][2]
                    lua.execute(f"clear=false cb.MC_POST_COMPLETION_EVENT(nil,{code}) "
                                f"cb.MC_POST_GAME_END(nil,{outcome})")
                    self.assertEqual(self.attempt(lua)["result"], expected)
        lua = self.route_engine("Beast")
        lua.execute("kill(951,40) cb.MC_POST_GAME_END(nil,false)")
        self.assertEqual(self.attempt(lua)["result"], "wrong-ending")
        lua = self.route_engine("Mother")
        lua.execute("kill(912,10) dead=true update(10) cb.MC_POST_GAME_END(nil,true)")
        self.assertEqual(self.attempt(lua)["result"], "death")

    def test_save_menu_one_shot_and_rush(self):
        lua = self.engine()
        lua.execute("""
            cb.MC_POST_SAVESLOT_LOAD(nil,1,false,1)
            cb.MC_POST_SAVESLOT_LOAD(nil,1,false,0)
            render(179)
            assert(menu==2 and view.X==40 and view.Y==115 and not input())
            render(1)
            assert(not cb.MC_MENU_INPUT_ACTION(nil,nil,1,15))
            assert(input() and input())
            assert(cb.MC_MENU_INPUT_ACTION(nil,nil,0,14))
            assert(cb.MC_MENU_INPUT_ACTION(nil,nil,2,14)==1)
            render(4)
            assert(not input())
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
            for wave=1,14 do clear=false update(1) clear=true update(6) end
            assert(not events[#events]:find("finish"))
            rush=true
            update(3)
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

    def test_private_window_confirmation(self):
        for change in ("", "selection=2", "del=true", "menu=4", "cb.MC_POST_SAVESLOT_LOAD(nil,1,true,1)"):
            with self.subTest(change=change):
                lua = self.engine(local_keys=True)
                lua.execute("""
                    cb.MC_POST_SAVESLOT_LOAD(nil,1,false,0)
                    render(60) menu=2 render(210) assert(input())
                """ + change + "\nrender(65) assert(not started)")
                events = list(lua.globals().events.values())
                self.assertEqual(events.count("[PilotLab] menu key title"), 1)
                self.assertEqual(events.count("[PilotLab] menu key save"), int(not change))
                if not change:
                    lua.execute("render(48) cb.MC_POST_SAVESLOT_LOAD(nil,1,true,1) menu=3 render(30) assert(started)")

    def test_slot_must_match_after_confirmation(self):
        for change in ("cb.MC_POST_SAVESLOT_LOAD(nil,1,true,0)",
                       "cb.MC_POST_SAVESLOT_LOAD(nil,1,false,1)",
                       "cb.MC_POST_SAVESLOT_LOAD(nil,1,true,1) unlocked=false"):
            with self.subTest(change=change):
                lua = self.engine()
                lua.execute("render(180) assert(input()) menu=3\n" + change + "\nrender(31) assert(not started)")
                self.assertIn("abort", list(lua.globals().events.values())[-1])

    def test_reject_partial_profile_even_with_d6(self):
        for flag in (637, 490, 407):
            lua = self.engine()
            lua.globals().missingFlag = flag
            lua.execute("""render(180) assert(input()) menu=3
                        cb.MC_POST_SAVESLOT_LOAD(nil,1,true,1)
                        render(31) assert(not started)""")
            self.assertIn("abort profile before start", list(lua.globals().events.values())[-1])
        lua = self.engine()
        lua.execute("""render(180) assert(input()) menu=3
                    cb.MC_POST_SAVESLOT_LOAD(nil,1,true,1)
                    render(31) assert(started)
                    missingFlag=637
                    cb.MC_POST_GAME_STARTED(nil,false)""")
        self.assertIn("abort profile after start", list(lua.globals().events.values())[-1])

    def test_exact_reference_frame_and_unsigned_seed(self):
        job = (0, 1, 3310541045)
        ref = dict(seed=job[2], start="0 1 105 Auto 139".split(), masks=[0] * 5)
        lua = self.engine(job=job, reference=ref)
        lua.execute("""
            Isaac.GetPlayer(0).GetActiveItem=function() return 105 end
            begin() update(137) assert(not enabled)
            update(1) assert(enabled and routeIndex==1)
            update(4) assert(flushed)
        """)
        events = list(lua.globals().events.values())
        self.assertIn("[PilotLab] replay enable 139", events)
        self.assertIn("[PilotLab] replay result 3310541045 reference-end 5 -", events)
        self.assertEqual(native.summary(native.results(events, SEED))["pending"], 374)
        lua = self.engine(job=job, reference=ref)
        lua.execute("begin() update(138) assert(not enabled)")
        self.assertIn("abort reference start mismatch", list(lua.globals().events.values())[-1])
        for start in ("0 0 105 Auto 139", "0 1 105 Auto 0", "0 1 105 Unknown 139", "11 1 105 Auto 139"):
            with self.assertRaises(ValueError):
                native.queue([], reference={**ref, "start": start.split()})
        with self.assertRaises(ValueError):
            native.queue([], reference={**ref, "seed": 2**32})

    def test_bouncing_between_two_clear_rooms(self):
        lua = self.engine()
        lua.execute("""
            stage,room=5,85
            begin()
            function hop(n)
                for i=1,n do room=room==85 and 86 or 85 update(8+i%2) end
            end
            hop(6) clear=false update(1) clear=true hop(5)
            assert(not events[#events]:find("finish"))
            hop(6)
        """)
        events = list(lua.globals().events.values())
        self.assertTrue(any("[PilotLab] loop 5 " in entry for entry in events))
        row, = native.summary(native.results(events, SEED))["attempts"]
        self.assertEqual(row["result"], "stuck")
        self.assertLess(row["frames"], 150)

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
            rush=true
            update(3)
        """)
        row, = native.summary(native.results(lua.globals().events.values(), SEED))["attempts"]
        self.assertEqual(row["slot"], 1)
        self.assertEqual(row["result"], "unverified")
        self.assertFalse(row["aligned"])


if __name__ == "__main__":
    unittest.main()
