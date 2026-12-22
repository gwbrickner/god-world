"""Notices when the real world is in trouble, and tells Graeson once (#386).

    uv run --frozen python infra/live_watch.py    # every 5 minutes, by godworld-live-watch.timer

It looks at five things: whether every service runs, whether time goes on in the world and fast
enough, whether the brain answers, how full the disk is, and how old the newest backup is. A
problem is pushed the second time in a row it's seen, so that an update or a restart of a minute
wakes nobody. It's pushed once, and once more when it's over.
"""

import argparse
import asyncio
import json
import shutil
import subprocess
import sys
import time
from collections.abc import Callable
from datetime import UTC, datetime
from pathlib import Path

import websockets
import world_ping

ROOT = Path(__file__).resolve().parents[1]
UNITS = ("model", "brain", "world", "panel")
SECONDS_PER_TICK = 5  # at normal speed, which the live world always runs at (decision 0054)
SLOWEST = 0.7  # below this share of the normal pace it falls behind
LOOK_SECONDS = 60
DISK_FULL = 0.9
BACKUP_HOURS = 2.5


async def _ticks_in(client: str, seconds: float) -> int:
    """How far time went on in the world in so many seconds."""
    async with websockets.connect(client, max_size=None) as ws:
        hello = {"client_version": "live-watch", "kind": "watcher"}
        await ws.send(json.dumps({"v": 1, "type": "hello", "id": "watch-1", "tick": 0, "body": hello}))
        first = last = None
        try:
            async with asyncio.timeout(seconds):
                async for raw in ws:
                    message = json.loads(raw)
                    if message["type"] == "snapshot":
                        first, last = message["tick"] if first is None else first, message["tick"]
        except TimeoutError:
            pass
        return 0 if first is None else last - first


def world_problem(client: str, seconds: float = LOOK_SECONDS) -> str:
    try:
        ticks = asyncio.run(_ticks_in(client, seconds))
    except (OSError, websockets.WebSocketException):
        return "the world doesn't answer"
    if ticks == 0:
        return "time stands still in the world"
    if ticks < seconds / SECONDS_PER_TICK * SLOWEST - 1:
        return "the world falls behind"
    return ""


def unit_problem(unit: str) -> str:
    command = ["systemctl", "--user", "is-active", "--quiet", f"godworld-live-{unit}.service"]
    return "" if subprocess.run(command).returncode == 0 else f"the {unit} doesn't run"


def disk_problem(folder: Path) -> str:
    disk = shutil.disk_usage(folder)
    return "the disk is almost full" if disk.used / disk.total >= DISK_FULL else ""


def backup_problem(live: Path, now: datetime) -> str:
    made = sorted(p.name for p in (live / "backups/hourly").glob("20*Z"))
    if not made:
        return "there's no backup"
    age = now - datetime.strptime(made[-1], "%Y%m%dT%H%M%SZ").replace(tzinfo=UTC)
    return "the last backup is too old" if age.total_seconds() > BACKUP_HOURS * 3600 else ""


def find(args: argparse.Namespace) -> list[str]:
    """Every problem there is now. When the world doesn't run, that it doesn't answer is no news."""
    found = [problem for unit in UNITS if (problem := unit_problem(unit))]
    if "the world doesn't run" not in found:
        found.append(world_problem(args.client))
    if "the brain doesn't run" not in found:
        found.append("the brain doesn't answer" if world_ping.brain_problem(args.brain) else "")
    found += [disk_problem(args.live), backup_problem(args.live, datetime.now(UTC))]
    return [problem for problem in found if problem]


def news(before: dict, found: list[str]) -> tuple[dict, list[str]]:
    """What to remember for next time, and what to push now. `before` is problem -> has it been pushed."""
    after = {problem: problem in before for problem in found}
    pushes = []
    fresh = [problem for problem in found if problem in before and not before[problem]]
    if fresh:
        pushes.append(f"LIVE WORLD: {', '.join(fresh)}")
    over = [problem for problem, was_pushed in before.items() if was_pushed and problem not in found]
    if over:
        pushes.append(f"live world is fine again (it was: {', '.join(over)})")
    return after, pushes


def push(kind: str, text: str) -> bool:
    link = "https://github.com/gwbrickner/god-world/blob/main/infra/README.md#the-real-world"
    return subprocess.run([ROOT / "infra/notify.sh", kind, text[:200], link]).returncode == 0


def watch(args: argparse.Namespace, send: Callable[[str, str], bool] = push) -> int:
    state = args.live / "watch.json"
    try:
        before = json.loads(state.read_text())
    except (OSError, ValueError):
        before = {}
    found = find(args)
    after, pushes = news(before, found)
    for text in pushes:
        if not send("blocked" if text.startswith("LIVE") else "report", text):
            after = {problem: before.get(problem, False) for problem in found}  # tried again next time
    state.write_text(json.dumps(after))
    print(f"live-watch: {', '.join(found) or 'all fine'}")
    return 1 if found else 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--live", type=Path, default=Path.home() / "godworld-live")
    parser.add_argument("--client", default="ws://127.0.0.1:8770/v1/client")
    parser.add_argument("--brain", default="http://127.0.0.1:8765")
    args = parser.parse_args()
    if not (args.live / "current").exists():
        print("live-watch: nothing to watch")
        return 0
    started = time.monotonic()
    status = watch(args)
    print(f"live-watch: took {time.monotonic() - started:.0f} s")
    return 0 if status in (0, 1) else status


if __name__ == "__main__":
    sys.exit(main())
