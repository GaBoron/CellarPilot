"""Seeded engine jobs and evidence checks for REPENTOGON's streaming debug log."""
import argparse
import csv
import json
import random
import re
from collections import Counter
from pathlib import Path

import save_fixture

PLAYERS = [n for n in range(38) if n not in (11, 12, 17, 20)]
BASE_NAMES = ("以撒", "抹大拉", "该隐", "犹大", "???", "夏娃", "参孙", "阿撒泻勒", "拉撒路",
              "伊甸", "游魂", "莉莉丝", "店主", "亚玻伦", "遗骸", "伯大尼", "雅各和以扫")
NAMES = dict(zip(PLAYERS, BASE_NAMES + tuple("堕化" + n for n in BASE_NAMES[:-1]) + ("堕化雅各",)))
ROUTES = ("Chest", "Dark", "Mega", "Rush", "Hush", "Void", "Mother", "Beast", "Isaac", "Satan", "Greed")
# Independent checks for recorded evidence, including logs from older drivers.
# Each tuple contains legal stages, final NPC type.variant and completion event.
FINALS = {
    "Chest": ((11,), "102.1", 4), "Dark": ((11,), "273.0", 5),
    "Mega": ((11,), "275.0", 6), "Rush": ((5, 6), "flag.33", None),
    "Hush": ((9,), "407.0", 9), "Void": ((12,), "412.0", 12),
    "Mother": ((7, 8), "912.10", 13), "Beast": ((13,), "951.0", 14),
    "Isaac": ((10,), "102.0", 1), "Satan": ((10,), "84.10", 2),
    "Greed": ((7,), "406.1", 11),
}


def matrix(seed):
    rng = random.Random(seed)
    pairs = [(p, i) for p in PLAYERS for i in range(2, 13)]
    rng.shuffle(pairs)
    # Assign seeds before changing the execution order to preserve existing runs.
    seen, first, rest = set(), [], []
    for (player, route), value in zip(pairs, rng.sample(range(1, 2**31), len(pairs))):
        (rest if player in seen else first).append((player, route, value))
        seen.add(player)
    return first + rest


def queue(jobs, updates=6, *, reference=None):
    if not 0 <= updates <= 128:
        raise ValueError("updates must be in 0..128")
    replay = ""
    if reference is not None:
        player, difficulty, item, route, frame = reference["start"]
        player, difficulty, item, frame = map(int, (player, difficulty, item, frame))
        if jobs or difficulty != (3 if route == "Greed" else 1) or item < 0 or not 0 < frame < 135000:
            raise ValueError("Expected a single Hard or Greedier trace with a valid start frame")
        length = len(reference["masks"])
        if not 0 < length <= 135000:
            raise ValueError("Invalid reference length")
        route_id = 1 if route == "Auto" else ROUTES.index(route) + 2
        jobs = [(player, route_id, reference["seed"])]
        replay = f"queue.replay={{frame={frame},item={item},length={length}}}\n"
    entries = []
    for player, route, seed in jobs:
        if player not in PLAYERS or route not in range(1 if replay else 2, 13) or not 0 < seed < 2**32:
            raise ValueError("invalid player, route, or seed")
        entries.append("{%d,%d,%d}" % (player, route, seed))
    return "local queue={updates=%d,\n%s}\n" % (updates, ",\n".join(entries)) + replay


DEATH = re.compile(r"Game Over\. Killed by \(([^)]+)\) spawned by \(([^)]+)\) damage flags \((\d+)\)")
STAGE = re.compile(r"Level::Init m_Stage (\d+)")
START = re.compile(r"RNG Start Seed: ([A-Z0-9]{4} [A-Z0-9]{4}) \((\d+)\)")
TERMINAL = {"win", "death", "timeout", "stuck", "disabled", "wrong-ending", "mismatch"}


def _engine_line(row, line):
    if "[Cellar Pilot] Request " in line:
        action = line.split("[Cellar Pilot] Request ", 1)[1].strip()
        row["requests"] = row.get("requests", 0) + 1
        actions = row.setdefault("actions", {})
        actions[action] = actions.get(action, 0) + 1
    elif match := STAGE.search(line):
        row["stage"] = int(match[1])
        row["deepest"] = max(row["deepest"], row["stage"])
    elif match := DEATH.search(line):
        row.update(killer=match[1], spawner=match[2], damage_flags=int(match[3]))
    elif match := START.search(line):
        row.update(seed_code=match[1], engine_seed=int(match[2]))


def _event(row, name, values):
    """Only records inside one run may supply evidence for its result."""
    if name == "profile":
        slot, = values
        if "slot" in row and row["slot"] != int(slot):
            row["invalid"] = "slot-changed"
        row["slot"] = int(slot)
    elif name == "unselected":
        row["unselected"] = True
    elif name == "fixture":
        fixture, count = values
        if fixture != "dead-god" or int(count) != len(save_fixture.REQUIRED) or "fixture" in row:
            raise ValueError("invalid fixture")
        row["fixture"] = fixture
    elif name == "used":
        source, requested, actual, frame = values
        if source not in ("Item", "Pocket", "Card", "Pill") or int(frame)<0:
            raise ValueError("invalid action callback")
        key = f"{source} {int(requested)}" + (f" → {int(actual)}" if source == "Pill" else "")
        callbacks = row.setdefault("callbacks", {})
        callbacks[key] = callbacks.get(key, 0) + 1
    elif name == "loadout":
        player, value, item, difficulty, unlocked = values
        if unlocked not in ("true", "false") or "actual_player" in row:
            raise ValueError("invalid loadout")
        row.update(actual_player=int(player), actual_seed=int(value), active_item=int(item),
                   difficulty=int(difficulty), unlocked_29=unlocked == "true")
    elif name == "frame":
        frames, stage, room, x, y, red, soul = map(int, values[:7])
        if frames < row["frames"]:
            raise ValueError("frame counter reset")
        row.update(frames=frames, stage=stage, room=room, x=x, y=y, red=red, soul=soul,
                   deepest=max(row["deepest"], stage), status=" ".join(values[7:]))
    elif name == "boss":
        boss, room = values
        row.update(boss=boss, boss_room=int(room))
    elif name == "final":
        route, room, stage, frames, proof, method = values
        if ("proof" in row or row.get("boss") != route or row.get("boss_room") != int(room)
                or row.get("room") != int(room) or row.get("stage") != int(stage)
                or row["frames"] != int(frames)):
            raise ValueError("missing or conflicting boss evidence")
        row.update(final_route=route, final_room=int(room), final_stage=int(stage), final_frame=int(frames),
                   proof=proof, method=method)
    elif name == "result":
        value, outcome, frames, target = values
        if outcome not in TERMINAL or int(frames) < row["frames"]:
            raise ValueError("invalid outcome or frame count")
        row.update(result=outcome, claimed=outcome, frames=int(frames), target=target,
                   result_seed=int(value))


def _valid_final(row):
    route = row["route"]
    stages, npc, event = FINALS[route]
    if row.get("final_route") != route or row["final_stage"] not in stages:
        return False
    room = row["final_room"]
    if ((route == "Rush" and room != -5) or (route == "Mega" and room != -7)
            or (room in (-5, -7) and route not in ("Rush", "Mega"))):
        return False
    if (row["room"] != room or row["boss_room"] != room or row["stage"] != row["final_stage"]
            or row["frames"] != row["final_frame"]):
        return False
    if row["method"] != "clear" and not (row["method"] == "ending" and route in ("Mega", "Beast")):
        return False
    return row["proof"] == npc or (event is not None and row["proof"] == f"event.{event}")


def _validate(row):
    problems = []
    if "invalid" in row:
        problems.append(row["invalid"])
    if not row.get("begun"):
        problems.append("no-begin")
    if "actual_player" not in row:
        problems.append("no-loadout")
    elif (row["actual_player"] != row["player"] or row["actual_seed"] != row["seed"]
          or row["difficulty"] != (3 if row["route"] == "Greed" else 1)):
        problems.append("loadout-mismatch")
    if any(row.get(key, row["seed"]) != row["seed"] for key in ("engine_seed", "result_seed")):
        problems.append("seed-mismatch")
    if row["result"] == "win":
        if row["target"] != row["route"] or ("boss" in row and row["boss"] != row["route"]):
            row["result"] = "wrong-boss"
            problems.append("wrong-boss")
        elif "boss" not in row:
            problems.append("no-boss")
        elif not _valid_final(row):
            problems.append("invalid-final" if "proof" in row else "missing-final")
        if "killer" in row or row["frames"] == 0 or "room" not in row:
            problems.append("invalid-win")
    if row["result"] == "mismatch":
        problems.append("mismatch")
    if row["result"] not in ("running", "interrupted", "wrong-boss") and problems:
        row["result"] = "mismatch" if any("mismatch" in x for x in problems) else "unverified"
    row["aligned"] = (row.get("slot") == 1 and not row.get("unselected") and row.get("unlocked_29") is True
                      and row.get("fixture") == "dead-god"
                      and row.get("invalid") not in ("slot-changed", "invalid-profile", "invalid-fixture"))
    if not row["aligned"]:
        problems.append("profile")
        if row["result"] == "win":
            row["result"] = "unverified"
    row.update(diagnostic=bool(problems), issues=problems, seconds=round(row["frames"]/30, 2))


def results(lines, seed):
    """Latest attempt per group. A restart discards all prior evidence for that group."""
    rows = {s: dict(player=p, route=ROUTES[i-2], seed=s, result="pending") for p, i, s in matrix(seed)}
    current = None
    for line in lines:
        event = line.partition("[PilotLab] ")[2].split()
        if not event:
            if current:
                _engine_line(current, line)
            continue
        name, *values = event
        if name in ("ready", "launch", "begin", "finish", "abort"):
            continuing = name == "begin" and current and not current.get("begun")
            if current and not continuing:
                current["result"] = "interrupted"
                current = None
            if name not in ("launch", "begin"):
                continue
            try:
                player, second, third = map(int, values)
            except ValueError:
                if current:
                    current["invalid"] = "invalid-begin"
                continue
            value, route = (second, third) if name == "begin" else (third, second)
            if not continuing:
                old = rows.get(value)
                if not old:
                    continue
                current = rows[value] = dict(player=old["player"], route=old["route"], seed=value,
                                             result="running", attempts=old.get("attempts", 0)+1,
                                             frames=0, deepest=0)
            if (player != current["player"] or value != current["seed"]
                    or route != ROUTES.index(current["route"])+2):
                current["invalid"] = "job-mismatch"
            current["begun"] = name == "begin"
        elif current:
            try:
                _event(current, name, values)
            except ValueError:
                current["invalid"] = "invalid-" + name
                if name == "result":
                    current["result"] = "interrupted"
            if name == "result":
                current = None
    for row in rows.values():
        if row["result"] != "pending":
            _validate(row)
    return list(rows.values())


def resume_index(rows, first, end):
    """Only advance over consecutive verified terminal outcomes."""
    for index in range(first, end):
        row = rows[index]
        if row["result"] == "pending":
            if index == first:
                raise ValueError("Engine exited before starting an attempt")
            return index
        if row["result"] in ("interrupted", "running"):
            return index
        if row["diagnostic"] or row["result"] not in TERMINAL:
            raise ValueError(f"Unverified outcome at queue offset {index}")
    return end


def summary(rows):
    counts = Counter(r["result"] for r in rows)
    attempts = [r for r in rows if r["result"] != "pending"]
    return {"jobs": len(rows), "won": counts["win"], "pending": counts["pending"],
            "running": counts["running"], "interrupted": counts["interrupted"],
            "completed": len(attempts)-counts["running"]-counts["interrupted"],
            "diagnostic": sum(r["diagnostic"] for r in attempts), "counts": dict(counts),
            "attempts": attempts}


def report(path, seed):
    with Path(path).open(encoding="utf-8", errors="replace") as stream:
        return summary(results(stream, seed))


RESULT_NAMES = {
    "pending": "未开始", "running": "进行中", "interrupted": "中断", "win": "目标完成",
    "death": "死亡", "timeout": "超时", "stuck": "清房后卡住", "disabled": "托管停用",
    "wrong-ending": "错误结局", "wrong-boss": "目标误判", "mismatch": "对局不匹配",
    "unverified": "无法验证",
}
COLUMNS = {
    "player": "计划角色编号", "name": "角色", "route": "目标路线", "seed": "计划种子", "seed_code": "游戏种子",
    "result": "本次结果", "attempts": "尝试次数", "diagnostic": "仅诊断", "issues": "验证标记",
    "slot": "原始存档槽", "fixture": "测试档", "unlocked_29": "成就29已解锁", "aligned": "存档对齐",
    "actual_player": "实际角色编号", "actual_seed": "实际种子", "difficulty": "实际难度",
    "active_item": "初始主动编号", "deepest": "最深层编号", "stage": "最后楼层编号",
    "room": "最后采样房间", "frames": "逻辑帧数", "seconds": "游戏时间（秒）",
    "status": "最后采样动作", "requests": "使用请求数", "actions": "使用请求明细（含炸弹）",
    "callbacks": "游戏使用回调（空白表示无记录）",
    "proof": "终点证据", "method": "完成方式", "killer": "致死来源", "spawner": "来源生成者",
    "damage_flags": "伤害标志", "boss": "击杀目标", "boss_room": "击杀房间", "claimed": "引擎报告",
}


def _cell(row, key):
    value = row.get(key, "")
    if key == "name":
        return NAMES[row["player"]]
    if key in ("actions", "callbacks"):
        value = " | ".join(f"{k} ×{v}" for k, v in row.get(key, {}).items())
    if key == "result":
        return RESULT_NAMES[value]
    if key == "issues":
        return ", ".join(value)
    if isinstance(value, bool):
        return "是" if value else "否"
    if isinstance(value, str) and value.lstrip().startswith(("=", "+", "-", "@")):
        return "'" + value
    return value


def write_csv(stream, rows):
    writer = csv.writer(stream)
    writer.writerow(COLUMNS.values())
    for row in rows:
        writer.writerow(_cell(row, key) for key in COLUMNS)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path)
    parser.add_argument("--seed", type=int, default=166296294)
    parser.add_argument("--csv", type=Path, help="write all planned groups as UTF-8 CSV")
    args = parser.parse_args()
    with args.log.open(encoding="utf-8", errors="replace") as stream:
        rows = results(stream, args.seed)
    if args.csv:
        if args.csv.suffix.lower() != ".csv" or (args.csv.exists() and args.csv.samefile(args.log)):
            parser.error("--csv must point to a CSV file different from the source log")
        with args.csv.open("w", encoding="utf-8-sig", newline="") as stream:
            write_csv(stream, rows)
    totals = summary(rows)
    del totals["attempts"]
    print(json.dumps(totals))


if __name__ == "__main__":
    main()
