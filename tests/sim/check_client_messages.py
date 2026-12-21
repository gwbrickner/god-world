"""Check messages the sim really sent (JSON lines on stdin) against the sim-client schemas.

With --no-brain, the command in them has to fail for that reason.
"""

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "contracts"))
from test_messages import SCHEMAS, errors  # noqa: E402

EXPECTED = ["welcome", "world_static", "snapshot", "villager_detail", "command_status"]


def main() -> int:
    messages = [json.loads(line) for line in sys.stdin if line.startswith("{")]
    problems = [f"{m.get('type')} {m.get('id')}: {e}" for m in messages for e in errors(SCHEMAS / "client", m)]
    types = [m.get("type") for m in messages]
    problems += [f"the sim never sent {t}" for t in EXPECTED if t not in types]
    ticks = [m["tick"] for m in messages if m.get("type") == "snapshot"]
    if len(ticks) < 2 or ticks != sorted(set(ticks)):
        problems.append(f"snapshot ticks should go up, got {ticks}")
    speeds = [m["body"]["speed"] for m in messages if m.get("type") in ("welcome", "snapshot")]
    normal = {"mode": "normal", "until_tick": None, "until_text": None}
    fast = {"mode": "fast", "until_tick": 1440, "until_text": "spring day 2, year 1, 06:00"}
    if speeds[0] != normal or speeds[-1] != fast:
        problems.append(f"speed should go from normal to fast until tick 1440, got {speeds}")
    statuses = [m["body"]["status"] for m in messages if m.get("type") == "command_status"]
    expected = ["thinking", "planned", "cancelled", "thinking", "planned", "carried_out"]
    if "--no-brain" in sys.argv:
        expected = ["failed"]
    if statuses != expected:
        problems.append(f"the commands should go through {expected}, got {statuses}")
    ana = next(
        (m["body"]["villager"] for m in messages if m.get("type") == "villager_detail" and m["body"]["found"]), {}
    )
    mind = {name: ana.get(name) for name in ("thought", "reflection")}
    known = {"thought": "I could use a walk", "reflection": "Yesterday was a good day."}
    if mind != (dict.fromkeys(known) if "--no-brain" in sys.argv else known):
        problems.append(f"wrong mind for ana: {mind}")
    for problem in problems:
        print(f"FAIL {problem}")
    print(f"{len(messages)} messages checked, {len(problems)} problem(s)")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
