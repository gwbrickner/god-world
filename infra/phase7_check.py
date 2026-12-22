"""Phase 7's "done when" (decision 0040). Not run in CI: it runs a world for a long time.

    uv run --frozen python -u infra/phase7_check.py --fast | tee phase7.md
    uv run --frozen python -u infra/phase7_check.py --days 3 | tee -a phase7.md   # on staging, as lead

--fast runs a throwaway world with its own brain on free ports, without a model: the brain's
model is the script in infra/phase7_brain.py. The world starts with chosen ages (STARTING_AGES),
so that it soon has a child coming of age and an elder at the end of their life. Ticks run
quicker than at fast (--fast-tick-seconds, only for a throwaway world), which changes how
quickly they run and never what they do.

It watches the world as a client until it has seen a courtship, an engagement, a wedding, a
birth, a child coming of age and getting a job, and an elder dying of old age with a funeral
and a grave. Then it checks that each one was among the day's lines the news was written
from, and in the news itself, and that the wedding, the birth and the death are in the
history. It prints a Markdown report, and exits with 1 if any part failed.

--days N watches the staging world with the real model for N game days, as a client, the
way the earlier checks do: no errors from the world or in its and the brain's logs, the
brain's queue never drops a command or a plan (/v1/stats), and the model's seconds per
thought, by kind (the thought log). It also lists the life events it saw. It only reads.
"""

import argparse
import asyncio
import contextlib
import json
import os
import re
import shutil
import socket
import statistics
import subprocess
import sys
import tempfile
import time
import urllib.request
from collections import defaultdict
from dataclasses import dataclass, field
from datetime import UTC, datetime
from pathlib import Path

import websockets

ROOT = Path(__file__).resolve().parents[1]
DAY = 1440  # ticks
ADULT_AGE = 16  # life_stages.child_below in content/config/world.json
# Elsie comes of age at her first birthday, and courts once she's 18. Hanne is ill at
# her first one, and dies if she doesn't get better.
STARTING_AGES = {"elsie": 15, "hanne": 79}
TICK_SECONDS = 0.005
MAX_DAYS = 150  # Elsie and Jory took 80 days to get to 0.5 of the 0.6 that courting needs
START_SECONDS = 120

STAGING = Path.home() / "godworld-staging"
CLIENT = "ws://127.0.0.1:8770/v1/client"
STATS = "http://127.0.0.1:8765/v1/stats"
UNITS = ("godworld-staging", "godworld-brain")
# A thought of these kinds is never dropped (#295): a command, a recap (queued like one) and a plan.
NEVER_DROPPED = ("command", "recap", "morning_plan")


@dataclass
class Event:
    """Something the check waits for. `names` are the first names its lines have to mention."""

    what: str
    tick: int
    seconds: float  # real seconds from the start
    names: list[str]
    detail: str = ""


# What each event's line in the chronicle says (sim/memories.gd, sim/deaths.gd), and the kind
# it has in the history if it's kept there.
LINES = {
    "courtship": ("to court, and they're a couple now", None),
    "engagement": ("they're engaged now", None),
    "wedding": ("got married", "wedding"),
    "birth": ("was born", "birth"),
    "came of age": ("came of age", None),
    "got a job": (None, None),
    "died of old age": ("died of old age", "death"),
    "funeral": ("The village buried", None),
}
WANTED = tuple(LINES)


@dataclass
class Tracker:
    """What the world's messages showed. Has no clock and no world, so it's tested on its own."""

    tick: int = 0
    start_tick: int | None = None
    people: dict[str, dict] = field(default_factory=dict)  # id -> as in `families`
    history: list[dict] = field(default_factory=list)
    news: list[dict] = field(default_factory=list)
    news_input: list[str] = field(default_factory=list)  # the lines the news was written from
    events: dict[str, Event] = field(default_factory=dict)  # the first of each
    came_of_age: set[str] = field(default_factory=set)
    errors: list[str] = field(default_factory=list)

    def message(self, kind: str, tick: int, body: dict, seconds: float = 0.0) -> None:
        self.tick = max(self.tick, tick)
        handler = getattr(self, f"_on_{kind}", None)
        if handler is not None:
            handler(tick, body, seconds)

    def _seen(self, what: str, tick: int, seconds: float, names: list[str], detail: str = "") -> None:
        if what not in self.events:
            self.events[what] = Event(what, tick, seconds, names, detail)

    def _first_name(self, villager_id: str) -> str:
        return self.people[villager_id]["name"].split(" ")[0] if villager_id in self.people else villager_id

    def _on_snapshot(self, tick: int, body: dict, seconds: float) -> None:
        if self.start_tick is None:
            self.start_tick = tick
        for villager in body["villagers"]:
            if villager["id"] in self.came_of_age and villager.get("job"):
                self._seen("got a job", tick, seconds, [self._first_name(villager["id"])], villager["job"])
            activity = villager["activity"]
            if activity.startswith("at the funeral of "):
                name = activity.removeprefix("at the funeral of ")
                self._seen("funeral", tick, seconds, [name.split(" ")[0]])

    def _on_families(self, tick: int, body: dict, seconds: float) -> None:
        is_first = not self.people
        for person in body["people"]:
            old = self.people.get(person["id"])
            self.people[person["id"]] = person
            if is_first:
                continue
            if old is None and "died" not in person and person["parents"]:
                self._seen("birth", tick, seconds, [self._first_name(person["id"])])
                continue
            if old is None:
                continue
            partner, before = person["partner"], old["partner"]
            if partner is not None and (before is None or before["stage"] != partner["stage"]):
                what = {"courting": "courtship", "engaged": "engagement", "married": "wedding"}.get(partner["stage"])
                if what is not None and "died" not in person:
                    names = [self._first_name(person["id"]), self._first_name(partner["villager_id"])]
                    self._seen(what, tick, seconds, names)
            if old["age"] < ADULT_AGE <= person["age"] and "died" not in person:
                self.came_of_age.add(person["id"])
                self._seen("came of age", tick, seconds, [self._first_name(person["id"])])
            if "died" in person and "died" not in old and person["died"]["cause"] == "old_age":
                detail = f"at {person['age']}"
                self._seen("died of old age", person["died"]["tick"], seconds, [person["name"].split(" ")[0]], detail)

    def _on_history(self, tick: int, body: dict, seconds: float) -> None:
        self.history.extend(body["entries"])

    def _on_news(self, tick: int, body: dict, seconds: float) -> None:
        self.news.extend(body["entries"])

    def _on_error(self, tick: int, body: dict, seconds: float) -> None:
        self.errors.append(json.dumps(body))

    def is_done(self) -> bool:
        return set(WANTED) <= set(self.events)

    def results(self) -> list[tuple[str, bool, str]]:
        rows = []
        for what in WANTED:
            event = self.events.get(what)
            if event is None:
                rows.append((what, False, "never happened"))
                continue
            line, history_kind = LINES[what]
            parts = [f"after {event.seconds:.0f} s, tick {event.tick}", ", ".join(event.names)]
            parts += [event.detail] if event.detail else []
            is_ok = True
            if line is not None:
                for where, texts in (("the news input", self.news_input), ("the news", [e["text"] for e in self.news])):
                    found = _has(texts, line, event.names)
                    parts.append(f"in {where}" if found else f"**not in {where}**")
                    is_ok = is_ok and found
            if history_kind is not None:
                kept = [e["text"] for e in self.history if e["kind"] == history_kind]
                found = _has(kept, line, event.names)
                parts.append("in the history" if found else "**not in the history**")
                is_ok = is_ok and found
            rows.append((what, is_ok, "; ".join(parts)))
        if self.errors:
            rows.append(("no error messages from the world", False, f"{len(self.errors)}, the first: {self.errors[0]}"))
        return rows


def _has(texts: list[str], line: str, names: list[str]) -> bool:
    return any(line in text and all(name in text for name in names) for text in texts)


def news_input(thought_log: Path) -> list[str]:
    """Every line the brain was given to write a day's news from."""
    lines = []
    if thought_log.exists():
        for raw in thought_log.read_text(encoding="utf-8").splitlines():
            request = json.loads(raw).get("request", {})
            lines += request.get("news", {}).get("lines", [])
    return lines


def world_problems(log: str) -> list[str]:
    return [line for line in log.splitlines() if re.search(r"SCRIPT ERROR|^ERROR", line)]


def report(tracker: Tracker, game_ticks: int, real_seconds: float, problems: list[str]) -> str:
    rows = tracker.results()
    if problems:
        rows.append(("no errors in the world's log", False, f"{len(problems)}, the first: `{problems[0][:200]}`"))
    else:
        rows.append(("no errors in the world's log", True, "none"))
    ages = ", ".join(f"{name.capitalize()} {age}" for name, age in STARTING_AGES.items())
    out = [
        "## Phase 7 check, fast (no model)",
        "",
        f"A throwaway world with the scripted model (infra/phase7_brain.py), starting ages {ages}.",
        f"It ran {game_ticks / DAY:.1f} game days in {real_seconds / 60:.1f} real minutes.",
        "",
        "| | Part | What it saw |",
        "| --- | --- | --- |",
    ]
    out += [f"| {'✅' if ok else '❌'} | {name} | {detail} |" for name, ok, detail in rows]
    passed = all(ok for _, ok, _ in rows)
    out += ["", "**All parts passed.**" if passed else "**Some parts failed.**"]
    return "\n".join(out)


def free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def make_root(folder: Path) -> Path:
    """The project with its own content folder, where the starting ages are changed, and who decides how talks go."""
    root = folder / "root"
    root.mkdir()
    # A copy, not a link: Godot follows a link back here, and then reads our content.
    shutil.copytree(ROOT / "sim", root / "sim", symlinks=True)
    shutil.copytree(ROOT / "content", root / "content")
    shutil.copytree(ROOT / "schemas", root / "schemas")  # the brain link checks messages with them
    for villager_id, age in STARTING_AGES.items():
        path = root / "content/villagers" / f"{villager_id}.json"
        data = json.loads(path.read_text(encoding="utf-8"))
        data["age"] = age
        path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    # The scripted model says how talks go: always warmly, so that someone falls in love in time.
    path = root / "content/config/world.json"
    config = json.loads(path.read_text(encoding="utf-8"))
    config["talks"]["on"] = False
    path.write_text(json.dumps(config, indent=2) + "\n", encoding="utf-8")
    return root


async def wait_for(path: Path, pattern: str, seconds: float) -> re.Match:
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        found = re.search(pattern, path.read_text(encoding="utf-8", errors="replace")) if path.exists() else None
        if found:
            return found
        await asyncio.sleep(0.5)
    raise RuntimeError(f"never saw {pattern!r} in {path}")


async def watch(port: int, tracker: Tracker, max_ticks: int, started: float) -> None:
    async with websockets.connect(f"ws://127.0.0.1:{port}/v1/client", max_size=None) as ws:

        async def send(kind: str, body: dict) -> None:
            await ws.send(json.dumps({"v": 1, "type": kind, "id": f"check-{kind}", "tick": 0, "body": body}))

        await send("hello", {"client_version": "phase7-check", "kind": "pc"})
        await send("set_speed", {"mode": "fast"})
        async for raw in ws:
            message = json.loads(raw)
            tracker.message(message["type"], message.get("tick", 0), message["body"], time.monotonic() - started)
            if tracker.is_done() and tracker.tick >= max(e.tick for e in tracker.events.values()) + DAY + 60:
                return  # the last one's news is out
            if tracker.start_tick is not None and tracker.tick - tracker.start_tick >= max_ticks:
                return


async def run_fast(args: argparse.Namespace, folder: Path) -> int:
    root = make_root(folder)
    saves = folder / "saves"
    saves.mkdir()
    (saves / ".throwaway").touch()
    thought_log = folder / "thoughts.jsonl"
    brain_log, world_log = folder / "brain.log", folder / "world.log"
    godot = os.environ.get("GODOT", "godot")
    started = time.monotonic()
    with brain_log.open("w") as b_out, world_log.open("w") as w_out:
        brain = subprocess.Popen(
            [sys.executable, str(ROOT / "infra/phase7_brain.py"), "--port", "0"]
            + ["--memory-db", str(folder / "memory.sqlite"), "--thought-log", str(thought_log)],
            stdout=b_out,
            stderr=subprocess.STDOUT,
        )
        world = None
        try:
            found = await wait_for(brain_log, r"Uvicorn running on http://127\.0\.0\.1:(\d+)", START_SECONDS)
            port = free_port()
            world = subprocess.Popen(
                [godot, "--headless", "--path", str(root / "sim"), "--", "--server"]
                + ["--client-port", str(port), "--brain-url", f"ws://127.0.0.1:{found.group(1)}/v1/sim"]
                + ["--save-dir", str(saves), "--stop-file", str(folder / "stop")]
                + ["--fast-tick-seconds", str(args.tick_seconds)],
                stdout=w_out,
                stderr=subprocess.STDOUT,
            )
            await wait_for(world_log, r"clients can connect on port", START_SECONDS)
            tracker = Tracker()
            await watch(port, tracker, args.max_days * DAY, started)
            ticks = tracker.tick - (tracker.start_tick or 0)
            seconds = time.monotonic() - started
        finally:
            (folder / "stop").touch()
            if world is not None:
                with contextlib.suppress(subprocess.TimeoutExpired):
                    world.wait(60)
                if world.poll() is None:
                    world.kill()
            brain.terminate()
            brain.wait(30)
    tracker.news_input = news_input(thought_log)
    ages = {p["id"]: p["age"] for p in tracker.people.values() if p["id"] in STARTING_AGES}
    problems = world_problems(world_log.read_text(encoding="utf-8", errors="replace"))
    if any(ages.get(i, age) < age for i, age in STARTING_AGES.items()):
        problems.insert(0, f"the world didn't start with the chosen ages: {ages}")
    text = report(tracker, ticks, seconds, problems)
    print(text, flush=True)
    return 0 if "**All parts passed.**" in text else 1


def dropped(before: dict, after: dict) -> dict[str, int] | None:
    """Drops by trigger kind between two /v1/stats, or None if the brain started again in between."""
    counts = {kind: n - before.get(kind, 0) for kind, n in after.items()}
    if any(n < 0 for n in counts.values()) or set(before) - set(after):
        return None
    return {kind: n for kind, n in counts.items() if n}


def thought_seconds(thought_log: Path, started_at: str) -> tuple[dict[str, list[float]], int]:
    """The model's seconds per thought since `started_at`, by kind, and how many failed."""
    seconds: dict[str, list[float]] = defaultdict(list)
    failed = 0
    for path in sorted(thought_log.parent.glob(thought_log.name + "*")):
        for raw in path.read_text(encoding="utf-8").splitlines():
            entry = json.loads(raw)
            if entry["at"] < started_at:
                continue
            request = entry["request"]
            kind = "command" if entry.get("kind") == "command" else request.get("trigger", {}).get("kind", "?")
            seconds[kind].append(entry["seconds"])
            failed += entry["failure"] is not None
    return dict(seconds), failed


def seconds_text(seconds: dict[str, list[float]]) -> str:
    def one(kind: str, values: list[float]) -> str:
        return f"{kind} {len(values)}× median {statistics.median(values):.1f} s, longest {max(values):.1f} s"

    every = [value for values in seconds.values() for value in values]
    if not every:
        return "no thoughts"
    parts = [one("all", every)] + [one(kind, values) for kind, values in sorted(seconds.items())]
    return "; ".join(parts)


def staging_rows(
    tracker: Tracker, drops: dict[str, int] | None, seconds: dict[str, list[float]], failed: int, problems: list[str]
) -> list[tuple[str, bool, str]]:
    rows = []
    errors = tracker.errors + problems
    rows.append(("no errors", not errors, f"{len(errors)}, the first: `{errors[0][:200]}`" if errors else "none"))
    if drops is None:
        rows.append(("no command or plan dropped", False, "the brain started again during the run"))
    else:
        lost = {kind: n for kind, n in drops.items() if kind in NEVER_DROPPED}
        every = ", ".join(f"{n} {kind}" for kind, n in sorted(drops.items())) or "none"
        rows.append(("no command or plan dropped", not lost, f"dropped: {every}"))
    rows.append(("time per thought", bool(seconds), f"{seconds_text(seconds)}; failed: {failed}"))
    seen = ", ".join(f"{what} ({', '.join(e.names)})" for what, e in tracker.events.items()) or "none"
    rows.append(("life events seen (not needed)", True, seen))
    return rows


def journal_problems(since: str) -> list[str]:
    """Errors in the staging world's and brain's logs. Only lead can read them."""
    command = ["journalctl", "--user", "--no-pager", "-o", "cat", "--since", since]
    command += [arg for unit in UNITS for arg in ("-u", unit)]
    result = subprocess.run(command, capture_output=True, text=True)
    if result.returncode != 0:
        return [f"couldn't read the logs: {result.stderr.strip()[:150]}"]
    return world_problems(result.stdout) + [
        line for line in result.stdout.splitlines() if line.startswith(("ERROR:", "Traceback"))
    ]


def get_stats(url: str) -> dict:
    with urllib.request.urlopen(url, timeout=10) as response:
        return json.load(response)


async def watch_staging(args: argparse.Namespace, tracker: Tracker, started: float) -> None:
    """Reconnects when the world goes away, until it has run `days` game days."""
    while tracker.start_tick is None or tracker.tick - tracker.start_tick < args.days * DAY:
        try:
            async with websockets.connect(args.client, max_size=None) as ws:
                hello = {"v": 1, "type": "hello", "id": "check-hello", "tick": 0}
                await ws.send(json.dumps(hello | {"body": {"client_version": "phase7-check"}}))
                async for raw in ws:
                    message = json.loads(raw)
                    body, tick = message["body"], message.get("tick", 0)
                    tracker.message(message["type"], tick, body, time.monotonic() - started)
                    if tracker.start_tick is not None and tracker.tick - tracker.start_tick >= args.days * DAY:
                        return
        except (OSError, websockets.ConnectionClosed) as error:
            print(f"<!-- the world went away ({error}); trying again -->", flush=True)
        await asyncio.sleep(args.retry_seconds)


async def run_staging(args: argparse.Namespace, phase: str = "Phase 7") -> int:
    started_at = datetime.now(UTC)
    started = time.monotonic()
    before = get_stats(args.stats)["dropped_since_start"]
    tracker = Tracker()
    await watch_staging(args, tracker, started)
    after = get_stats(args.stats)["dropped_since_start"]
    seconds, failed = thought_seconds(args.thought_log, started_at.isoformat(timespec="milliseconds"))
    since = started_at.strftime("%Y-%m-%d %H:%M:%S UTC")
    rows = staging_rows(tracker, dropped(before, after), seconds, failed, journal_problems(since))
    real = time.monotonic() - started
    out = [
        f"## {phase} check, {args.days:g} game days on staging",
        "",
        f"From {since}, {real / 3600:.1f} real hours.",
        "",
        "| | Part | What it saw |",
        "| --- | --- | --- |",
    ]
    out += [f"| {'✅' if ok else '❌'} | {name} | {detail} |" for name, ok, detail in rows]
    passed = all(ok for _, ok, _ in rows)
    out += ["", "**All parts passed.**" if passed else "**Some parts failed.**"]
    print("\n".join(out), flush=True)
    return 0 if passed else 1


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--fast", action="store_true", help="the throwaway world without the model")
    parser.add_argument("--days", type=float, help="watch staging for this many game days")
    parser.add_argument("--client", default=CLIENT, help="staging's client address")
    parser.add_argument("--stats", default=STATS, help="staging brain's /v1/stats")
    parser.add_argument("--thought-log", type=Path, default=STAGING / "thoughts/thoughts.jsonl")
    parser.add_argument("--retry-seconds", type=float, default=10, help="between tries to reconnect")
    parser.add_argument("--max-days", type=int, default=MAX_DAYS, help="give up after this many game days")
    parser.add_argument("--tick-seconds", type=float, default=TICK_SECONDS, help="how long a tick takes")
    parser.add_argument("--keep", action="store_true", help="keep the world's folder, and say where it is")
    args = parser.parse_args()
    if args.fast == (args.days is not None):
        parser.error("give either --fast or --days")
    if args.days is not None:
        sys.exit(asyncio.run(run_staging(args)))
    folder = Path(tempfile.mkdtemp(prefix="phase7-"))
    try:
        code = asyncio.run(run_fast(args, folder))
    finally:
        if args.keep:
            print(f"\nThe world's folder: {folder}", file=sys.stderr)
        else:
            shutil.rmtree(folder, ignore_errors=True)
    sys.exit(code)


if __name__ == "__main__":
    main()
