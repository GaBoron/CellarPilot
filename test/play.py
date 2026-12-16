"""Run a suite or inspect one episode through the actual stdio MCP transport."""
import asyncio
import json
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / '.deps'))
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client


async def main():
    params = StdioServerParameters(command=sys.executable,
                                   args=[str(Path(__file__).with_name("server.py"))],
                                   env={k: v for k, v in os.environ.items()
                                        if k in ("PYTHONPATH", "ISAAC_ENUMS", "PILOT_MODROOT", "PILOT_ENGINE_LOG",
                                                 "PILOT_REFERENCE_LOG", "PILOT_TEST_SAVE", "PYTHONDONTWRITEBYTECODE")})
    async with stdio_client(params) as (reader, writer):
        async with ClientSession(reader, writer) as session:
            await session.initialize()
            names = [tool.name for tool in (await session.list_tools()).tools]
            checks = ["check_controls", "check_decisions", "check_supplies", "check_routes", "check_field",
                      "check_attacks", "check_pickups", "check_catalog", "check_forgotten"]
            assert set(names) == {"simulate", "benchmark", "engine_matrix", "engine_report", "compare_inputs",
                                  "switch_matrix", "route_matrix", "inventory_matrix", "check_unlocked", *checks}
            if os.environ.get("PILOT_TEST_SAVE"):
                checks.append("check_unlocked")
            cases = ["pursuit", "crossfire", "pillars", "route", "boss", "maze",
                     "strafe", "volley", "floor", "siege", "gap", "crowd"]
            if len(sys.argv) > 1:
                tasks = [(sys.argv[1], json.loads(sys.argv[2]))]
            else:
                tasks = [(check, {}) for check in checks]
                tasks.append(("inventory_matrix", {}))
                tasks.append(("route_matrix", {"seed": 166296294}))
                tasks.extend(("benchmark", {"scenario": s}) for s in cases)
                # Cover all four openings, side entries, pits, spawns and intercepted shots.
                tasks.append(("benchmark", {"scenario": "nest", "runs": 32}))
                tasks.append(("benchmark", {"scenario": "mushroom"}))
            failures = []
            for name, arguments in tasks:
                reply = await session.call_tool(name, arguments)
                if reply.isError:
                    raise RuntimeError(reply.content[0].text)
                result = reply.structuredContent or json.loads(reply.content[0].text)
                print(json.dumps(result, ensure_ascii=False), flush=True)
                if name in ("benchmark", "route_matrix", "switch_matrix") and result["failed"]:
                    failures.append(arguments.get("scenario", name))
    if failures and len(sys.argv) == 1:
        raise SystemExit("Failed default benchmarks: " + ", ".join(failures))


if __name__ == "__main__":
    asyncio.run(main())
