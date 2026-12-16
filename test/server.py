"""Headless standard I/O MCP server for repeatable Cellar Pilot playtests."""
import os
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / '.deps'))
from typing import Any, Literal

from lupa.lua53 import LuaRuntime
from mcp.server.fastmcp import FastMCP
import native
import pilot_trace
import save_fixture

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_ENUMS = Path(r"C:\Program Files (x86)\Steam\steamapps\common\The Binding of Isaac Rebirth\resources\scripts\enums.lua")
mcp = FastMCP("Cellar Pilot Lab")
Scenario = Literal["pursuit", "crossfire", "pillars", "route", "boss", "maze",
                   "strafe", "volley", "floor", "siege", "gap", "nest", "mushroom", "crowd"]


def load_game():
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute("ItemConfig={} RoomDescriptor={} function BitSet128() return 0 end")
    enums = Path(os.environ.get("ISAAC_ENUMS", DEFAULT_ENUMS))
    lua.execute(enums.read_text(encoding="utf-8-sig"), name="@enums.lua")
    lua.globals().modroot = Path(os.environ.get("PILOT_MODROOT", ROOT / "cellar_pilot")).as_posix()
    lua.globals().testroot = (ROOT / "test").as_posix()
    return lua.execute((ROOT / "test/simulator.lua").read_text(encoding="utf-8"), name="@simulator.lua")


def parallel(run, cases):
    # Preserve queue order. Each task loads a private Lua VM and returns
    # ordinary Python data, never shared Lua tables or callbacks.
    with ThreadPoolExecutor(max_workers=min(8, os.cpu_count() or 1)) as pool:
        return list(pool.map(run, cases))


def play(scenario, seed, frames, trace):
    outcome, samples = load_game().run(scenario, seed, frames, trace)
    result = dict(outcome.items())
    if trace:
        result["trace"] = [samples[i] for i in range(1, len(samples)+1)]
    return result


@mcp.tool()
def simulate(scenario: Scenario, seed: int = 1, frames: int = 1500, sample_every: int = 0) -> dict[str, Any]:
    """Play a bounded Lua episode. Optional frame samples show movement, HP and targeting."""
    if not 1 <= frames <= 3600 or not 0 <= sample_every <= 3600:
        raise ValueError("frames 1..3600, sample_every 0..3600")
    return play(scenario, seed, frames, max(10, sample_every) if sample_every else 0)


@mcp.tool()
def benchmark(scenario: Scenario, first_seed: int = 1, runs: int = 8) -> dict[str, Any]:
    """Compare outcomes on consecutive layout and enemy seeds."""
    if not 1 <= runs <= 40:
        raise ValueError("runs 1..40")
    results = parallel(lambda seed: play(scenario, seed, 1500, 0), range(first_seed, first_seed+runs))
    shots = sum(r.get("shots", 0) for r in results)
    landed = sum(r.get("landed", 0) for r in results)
    return {"scenario": scenario, "runs": runs,
            "won": sum(r["result"] == "win" for r in results),
            "damage": sum(r["hits"] for r in results),
            "shots": shots, "landed": landed, "accuracy": round(landed / shots, 4) if shots else None,
            "flicks": sum(r.get("flicks", 0) for r in results),
            "mean_frames": round(sum(r["frames"] for r in results)/runs),
            "failed": [r for r in results if r["result"] != "win"]}


@mcp.tool()
def check_unlocked() -> dict[str, Any]:
    """Check unlock-dependent Lua inputs against the read-only PILOT_TEST_SAVE fixture."""
    return save_fixture.check(load_game)


@mcp.tool()
def engine_matrix(seed: int) -> dict[str, Any]:
    """Build the exact queue for a deterministic 34 × 11 engine run."""
    jobs = native.matrix(seed)
    return {"seed": seed, "count": len(jobs), "queue": native.queue(jobs)}


def run_matrix(seed, first, count, chain):
    jobs = native.matrix(seed)
    if not 0 <= first < first + count <= len(jobs):
        raise ValueError("out of range matrix slice")
    grants = save_fixture.benefits(save_fixture.read()) if os.environ.get("PILOT_TEST_SAVE") else None
    def run(job):
        player, route, value = job
        row = dict(player=player, route=native.ROUTES[route-2], seed=value)
        game = load_game()
        if chain:
            frames, path, error = game.routeChain(*job, grants)
            return dict(row, frames=frames, path=path, error=error)
        frames, left = game.switchRoom(*job, grants)
        return dict(row, frames=frames, remaining=left)

    rows = parallel(run, jobs[first:first+count])
    return {"cases": len(rows), "save_grants": bool(grants),
            "failed": [r for r in rows if r["error" if chain else "remaining"]], "rows": rows}


@mcp.tool()
def switch_matrix(seed: int, first: int = 0, count: int = 34) -> dict[str, Any]:
    """Run the four-plate trap regression with different character IDs, routes and layouts."""
    return run_matrix(seed, first, count, False)


@mcp.tool()
def route_matrix(seed: int, first: int = 0, count: int = 34) -> dict[str, Any]:
    """Drive linked post-clear branch scenarios. No boss fights or engine wins are simulated."""
    return run_matrix(seed, first, count, True)


@mcp.tool()
def engine_report(seed: int) -> dict[str, Any]:
    """Read isolated REPENTOGON results from the configured engine log."""
    return native.report(os.environ["PILOT_ENGINE_LOG"], seed)


@mcp.tool()
def compare_inputs(seed: int) -> dict[str, Any]:
    """Compare logged control masks and trajectory checksums for one seed."""
    return pilot_trace.compare(os.environ["PILOT_REFERENCE_LOG"], os.environ["PILOT_ENGINE_LOG"], seed)


@mcp.tool()
def check_decisions() -> dict[str, Any]:
    """Check which pickup is actually touched under different inventory and room conditions."""
    return dict(load_game().decisions().items())


@mcp.tool()
def check_supplies() -> dict[str, Any]:
    """Verify item, card, rune and pill choices and the resulting one-frame inputs."""
    return dict(load_game().supplies().items())


@mcp.tool()
def inventory_matrix() -> dict[str, Any]:
    """Compare normalized free offers and active-use opportunities across all selectable roles."""
    game = load_game()
    grants = save_fixture.benefits(save_fixture.read()) if os.environ.get("PILOT_TEST_SAVE") else None
    rows = [dict(player=p, **dict(game.inventoryMatrix(p, grants).items())) for p in native.PLAYERS]
    return {"roles": len(rows), "save_grants": bool(grants),
            "offers": sum(r["offers"] for r in rows), "rows": rows}


@mcp.tool()
def check_catalog() -> dict[str, Any]:
    """Verify every standard inventory ID and key effect distinctions."""
    return dict(load_game().catalog().items())


@mcp.tool()
def check_pickups() -> dict[str, Any]:
    """Check pickup and equipment decisions with actual directional inputs."""
    return dict(load_game().pickups().items())


@mcp.tool()
def check_forgotten() -> dict[str, Any]:
    """Check skeleton throws, recovery and shared-controller ownership."""
    return dict(load_game().forgotten().items())


@mcp.tool()
def check_attacks() -> dict[str, Any]:
    """Check charge releases, concave cover and explosive landings with real input callbacks."""
    return dict(load_game().attacks().items())


@mcp.tool()
def check_field() -> dict[str, Any]:
    """Drive through breakable obstacles, shortcuts and guarded doorways."""
    return dict(load_game().field().items())


@mcp.tool()
def check_routes() -> dict[str, Any]:
    """Exercise route switches, branch gates, payments and secret room inputs."""
    return dict(load_game().routes().items())


@mcp.tool()
def check_controls() -> dict[str, Any]:
    """Check enable/disable, scope and paused input behavior through registered callbacks."""
    return dict(load_game().check().items())


if __name__ == "__main__":
    mcp.run(transport="stdio")
