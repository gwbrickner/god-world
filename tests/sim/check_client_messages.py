"""Check messages the sim really sent (JSON lines on stdin) against the sim-client schemas."""

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "contracts"))
from test_messages import SCHEMAS, errors  # noqa: E402

EXPECTED = ["welcome", "world_static", "snapshot", "villager_detail"]


def main() -> int:
    messages = [json.loads(line) for line in sys.stdin if line.startswith("{")]
    problems = [f"{m.get('type')} {m.get('id')}: {e}" for m in messages for e in errors(SCHEMAS / "client", m)]
    types = [m.get("type") for m in messages]
    problems += [f"the sim never sent {t}" for t in EXPECTED if t not in types]
    ticks = [m["tick"] for m in messages if m.get("type") == "snapshot"]
    if len(ticks) < 2 or ticks != sorted(set(ticks)):
        problems.append(f"snapshot ticks should go up, got {ticks}")
    for problem in problems:
        print(f"FAIL {problem}")
    print(f"{len(messages)} messages checked, {len(problems)} problem(s)")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
