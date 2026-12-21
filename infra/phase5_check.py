"""Phase 5's "done when" on the staging world (decision 0028). Not run in CI: it
needs the real world, brain and model, and takes about 10 real hours.

    uv run --frozen python infra/phase5_check.py --days 7 > phase5.md

Over --days game days it checks that everyone works their hours, stock rises and
falls without ever going wrong, food runs low at least once and villagers
forage, regrowth shows, a building Graeson orders gets built, and a villager
proposal reaches him.

It stays connected as a PC client and reconnects after a deploy. Days run at
normal speed; at --fast-at each evening it fast-forwards to the morning. On
the second day at --build-at it orders --build and confirms the plan. It
leaves proposals unanswered: they are Graeson's. Every real minute it reads the
brain's /v1/stats. It prints a Markdown report at the end.
"""

import argparse
import asyncio
import itertools
import json
import time
import urllib.request
from collections import defaultdict
from datetime import UTC, datetime
from pathlib import Path

import websockets

HOME = Path.home() / "godworld-staging"
CLIENT = "ws://127.0.0.1:8770/v1/client"
STATS = "http://127.0.0.1:8765/v1/stats"
BUILD = "build a storehouse near the forest"
DAY = 1440
WORK_WORDS = ("gather", "carry", "build", "making", "fetch")
FORAGE_WORDS = ("berr", "fish", "forag")

ids = (f"p5-{n}" for n in itertools.count(1))


def envelope(kind: str, body: dict) -> str:
    return json.dumps({"v": 1, "type": kind, "id": next(ids), "tick": 0, "body": body})


def clock(time_text: str) -> str:
    return time_text.rsplit(", ", 1)[-1]


def day_of(time_text: str) -> str:
    return time_text.split(", ")[0]


def minutes(hh_mm: str) -> int:
    hours, mins = hh_mm.split(":")
    return int(hours) * 60 + int(mins)


class Tracker:
    """What the snapshots showed. Pure, so it's tested without a world."""

    def __init__(self, work_start: str = "08:00", work_end: str = "16:00", meal: str = "12:00", low_food: int = 8):
        self.work = (minutes(work_start), minutes(work_end))
        self.meal = minutes(meal)
        self.low_food = low_food
        self.start_tick: int | None = None
        self.tick = 0
        self.time_text = ""
        self.villagers: list[str] = []
        self.worked: dict[str, dict[str, int]] = defaultdict(lambda: defaultdict(int))  # day -> villager -> minutes
        self.workers: dict[str, set[str]] = defaultdict(set)  # day -> villagers with a job
        self.span: dict[str, list[int]] = {}  # day -> first and last minute seen
        self.totals: dict[str, list[int]] = defaultdict(list)  # item -> village total, per snapshot
        self.rises: dict[str, int] = defaultdict(int)
        self.falls: dict[str, int] = defaultdict(int)
        self.negative: list[str] = []
        self.food_low_at = ""
        self.foraging: set[str] = set()
        self.left: dict[str, int] = {}  # place -> amount, last seen
        self.regrew: dict[str, int] = defaultdict(int)  # place -> times it went up
        self.projects: dict[str, dict] = {}  # id -> latest seen
        self.built: list[str] = []  # place ids made from buildings
        self.proposals: dict[str, dict] = {}

    def snapshot(self, tick: int, body: dict) -> None:
        step = 0 if self.start_tick is None else max(0, tick - self.tick)
        if self.start_tick is None:
            self.start_tick = tick
        self.tick = tick
        self.time_text = body["time_text"]
        self.villagers = [v["id"] for v in body["villagers"]]
        day, minute = day_of(self.time_text), minutes(clock(self.time_text))
        span = self.span.setdefault(day, [minute, minute])
        span[0], span[1] = min(span[0], minute), max(span[1], minute)
        at_work = self.work[0] <= minute < self.work[1] and not self.meal <= minute < self.meal + 60

        totals: dict[str, int] = defaultdict(int)
        for store in body.get("stores", {}).values():
            for item, count in store.items():
                totals[item] += count
                if count < 0:
                    self.negative.append(f"{item} {count} at {self.time_text}")
        for item, count in totals.items():
            series = self.totals[item]
            if series and count > series[-1]:
                self.rises[item] += 1
            elif series and count < series[-1]:
                self.falls[item] += 1
            series.append(count)
        food = totals.get("food", 0)
        has_stores = "stores" in body
        if has_stores and food <= self.low_food and not self.food_low_at:
            self.food_low_at = self.time_text

        for v in body["villagers"]:
            activity = v.get("activity", "").lower()
            if "job" in v:
                self.workers[day].add(v["id"])
                if at_work and any(w in activity for w in WORK_WORDS):
                    self.worked[day][v["id"]] += step
            if has_stores and food <= self.low_food and any(w in activity for w in FORAGE_WORDS):
                self.foraging.add(v["id"])

        for place, amount in body.get("resources", {}).items():
            if place in self.left and amount > self.left[place]:
                self.regrew[place] += 1
            self.left[place] = amount
        for project in body.get("projects", []):
            self.projects[project["id"]] = project
        for proposal in body.get("proposals", []):
            self.proposals.setdefault(proposal["id"], proposal)

    def world_static(self, body: dict) -> None:
        self.built = [p["id"] for p in body.get("places", []) if p.get("building")]

    def results(self, work_hours_needed: float = 6) -> list[tuple[str, bool, str]]:
        """Each part of the done-when: (what, passed, the numbers)."""
        short = []
        # only days whose whole work time was watched
        full_days = [
            d
            for d, (first, last) in self.span.items()
            if self.workers[d] and first <= self.work[0] and last >= self.work[1] - 1
        ]
        for day in full_days:
            for villager in sorted(self.workers[day]):
                hours = self.worked[day].get(villager, 0) / 60
                if hours < work_hours_needed:
                    short.append(f"{villager} {hours:.1f} h on {day}")
        moved = [i for i in self.totals if self.rises[i] and self.falls[i]]
        regrown = {p: n for p, n in self.regrew.items() if n}
        done = [p for p in self.projects.values() if p["progress"] >= 1] or self.built
        return [
            (
                f"Everyone works their hours (at least {work_hours_needed:g} h a work day)",
                bool(full_days) and not short,
                f"{len(full_days)} days with workers; short: {', '.join(short) or 'none'}",
            ),
            (
                "Stock rises and falls, and never goes wrong",
                bool(moved) and not self.negative,
                f"items that rose and fell: {', '.join(sorted(moved)) or 'none'}; "
                f"end totals { ({i: s[-1] for i, s in sorted(self.totals.items())}) }; "
                f"negative: {', '.join(self.negative) or 'none'}",
            ),
            (
                f"Food runs low (at most {self.low_food}) and they forage",
                bool(self.food_low_at) and bool(self.foraging),
                f"low at {self.food_low_at or 'never'}; foraging: {', '.join(sorted(self.foraging)) or 'nobody'}",
            ),
            ("Regrowth shows", bool(regrown), f"places that grew back: {regrown or 'none'}"),
            (
                "An ordered building gets built",
                bool(done),
                f"projects seen: {len(self.projects)}; buildings standing: {', '.join(self.built) or 'none'}",
            ),
            (
                "A villager proposal reaches Graeson",
                bool(self.proposals),
                "; ".join(f"{p['name']}: {p['label']} ({p['reason']})" for p in self.proposals.values()) or "none",
            ),
        ]


class Run:
    def __init__(self, args: argparse.Namespace) -> None:
        self.args = args
        self.started_at = datetime.now(UTC).isoformat(timespec="milliseconds")
        self.seen = Tracker(low_food=args.low_food)
        self.order: dict = {}
        self.fast_days: set[str] = set()
        self.stats: list[dict] = []
        self.reconnects = 0

    @property
    def end_tick(self) -> int:
        return (self.seen.start_tick or 0) + self.args.days * DAY

    def finished(self) -> bool:
        return self.seen.start_tick is not None and self.seen.tick >= self.end_tick


async def session(run: Run) -> None:
    async with websockets.connect(run.args.client, max_size=None) as ws:
        await ws.send(envelope("hello", {"client_version": "phase5-check"}))
        statuses: asyncio.Queue = asyncio.Queue()

        async def receive() -> None:
            async for raw in ws:
                message = json.loads(raw)
                if message["type"] == "snapshot":
                    run.seen.snapshot(message["tick"], message["body"])
                elif message["type"] == "world_static":
                    run.seen.world_static(message["body"])
                elif message["type"] == "command_status":
                    await statuses.put(message["body"])

        async def order_building() -> None:
            run.order = {"given": run.seen.time_text, "text": run.args.build}
            await ws.send(envelope("command", {"text": run.args.build, "scope": {"all": True}}))
            while True:
                status = await asyncio.wait_for(statuses.get(), 900)
                run.order.setdefault("statuses", []).append(status["status"])
                if status["status"] == "planned":
                    run.order["plan"] = status.get("summary", "")
                    await ws.send(envelope("command_confirm", {"command_id": status["command_id"], "confirmed": True}))
                elif status["status"] in ("carried_out", "failed", "cancelled"):
                    run.order |= {"end": status["status"], "detail": status.get("detail", "")}
                    return

        receiver = asyncio.create_task(receive())
        try:
            while not run.finished():
                await asyncio.sleep(2)
                if receiver.done():
                    receiver.result()
                    return
                seen = run.seen
                if not seen.time_text:
                    continue
                now, today = clock(seen.time_text), day_of(seen.time_text)
                if now >= run.args.fast_at and today not in run.fast_days:
                    run.fast_days.add(today)
                    await ws.send(envelope("set_speed", {"mode": "fast", "until": {"next": "morning"}}))
                second_day = seen.tick - (seen.start_tick or 0) >= DAY
                if not run.order and second_day and now >= run.args.build_at:
                    await order_building()
        finally:
            receiver.cancel()


async def sample_stats(run: Run) -> None:
    while not run.finished():
        try:
            with urllib.request.urlopen(run.args.stats, timeout=10) as response:
                stats = json.load(response)
            run.stats.append({"queue": stats["queue_length"], **stats["last_minutes"]["10"]})
        except OSError:
            pass
        await asyncio.sleep(60)


async def drive(run: Run) -> None:
    stats = asyncio.create_task(sample_stats(run))
    while not run.finished():
        try:
            await session(run)
        except (OSError, websockets.ConnectionClosed, TimeoutError) as e:
            run.reconnects += 1
            print(f"<!-- connection lost at {run.seen.time_text or '?'}: {e!r}; reconnecting -->", flush=True)
            await asyncio.sleep(10)
    stats.cancel()


def report(run: Run) -> str:
    seen = run.seen
    results = seen.results(run.args.work_hours)
    passed = all(ok for _, ok, _ in results)
    out = [
        f"**Phase 5 check: {'passed' if passed else 'not passed'}.** {run.args.days} game days, "
        f"ticks {seen.start_tick} to {seen.tick}, real {run.started_at[:16]} to "
        f"{datetime.now(UTC).isoformat()[:16]} UTC, {run.reconnects} reconnects\n",
        "| Part | Result | Numbers |",
        "| --- | --- | --- |",
    ]
    out += [f"| {what} | {'yes' if ok else 'no'} | {numbers} |" for what, ok, numbers in results]
    out.append(f"\n- **Build order:** {run.order or 'not given'}")
    if run.stats:
        out.append(
            f"- **Budget** (/v1/stats, 10-minute windows, {len(run.stats)} samples): peak "
            f"{max(s['thoughts_per_minute'] for s in run.stats)} thoughts/min, largest queue "
            f"{max(s['queue'] for s in run.stats)}, {sum(1 for s in run.stats if s['dropped'])} windows with drops."
        )
    return "\n".join(out)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--days", type=int, default=7)
    parser.add_argument("--build", default=BUILD, help="the building order given on the second day")
    parser.add_argument("--build-at", default="08:30", help="game time for it (HH:MM)")
    parser.add_argument("--fast-at", default="22:00", help="game time each evening to fast-forward to the morning")
    parser.add_argument("--work-hours", type=float, default=6, help="hours of work each adult must show a day")
    parser.add_argument("--low-food", type=int, default=8, help="food in the stores that counts as running low")
    parser.add_argument("--client", default=CLIENT)
    parser.add_argument("--stats", default=STATS)
    run = Run(parser.parse_args())
    started = time.monotonic()
    asyncio.run(drive(run))
    print(report(run))
    print(f"\n<!-- {time.monotonic() - started:.0f} s -->")


if __name__ == "__main__":
    main()
