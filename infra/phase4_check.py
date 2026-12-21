"""Phase 4's "done when" on the staging world (decision 0025). Not run in CI: it
needs the real world, brain and model, and takes about 6 real hours.

    uv run --frozen python infra/phase4_check.py --days 3 > phase4.md

It stays connected as a PC client, so the world runs at normal speed, and
reconnects when a deploy restarts it. Every game day at noon it inspects each
villager; on the first evening at --order-at it gives an unreasonable order
("everyone go to the well" at bedtime) and confirms it; every real minute it
reads the brain's /v1/stats. At the end it reads the thought log and the memory
file for what happened during the run, and prints a Markdown report.
"""

import argparse
import asyncio
import itertools
import json
import sqlite3
import time
import urllib.request
from collections import defaultdict
from datetime import UTC, datetime
from pathlib import Path

import websockets

HOME = Path.home() / "godworld-staging"
CLIENT = "ws://127.0.0.1:8770/v1/client"
STATS = "http://127.0.0.1:8765/v1/stats"
ORDER = "everyone go to the well"
DAY = 1440

ids = (f"p4-{n}" for n in itertools.count(1))


def envelope(kind: str, body: dict) -> str:
    return json.dumps({"v": 1, "type": kind, "id": next(ids), "tick": 0, "body": body})


def clock(time_text: str) -> str:
    return time_text.rsplit(", ", 1)[-1]


def day_of(time_text: str) -> str:
    return time_text.split(", ")[0]


class Run:
    def __init__(self, args: argparse.Namespace) -> None:
        self.args = args
        self.started_at = datetime.now(UTC).isoformat(timespec="milliseconds")
        self.start_tick: int | None = None
        self.tick = 0
        self.time_text = ""
        self.villagers: list[str] = []
        self.inspected: dict[str, dict[str, dict]] = {}  # game day -> villager -> fields seen
        self.noon_done: set[str] = set()
        self.order: dict = {}  # what happened to the unreasonable order
        self.stats: list[dict] = []
        self.reconnects = 0

    @property
    def end_tick(self) -> int:
        return (self.start_tick or 0) + self.args.days * DAY

    def finished(self) -> bool:
        return self.start_tick is not None and self.tick >= self.end_tick


async def session(run: Run) -> None:
    """One connection, until the world goes away or the run is over."""
    async with websockets.connect(run.args.client, max_size=None) as ws:
        await ws.send(envelope("hello", {"client_version": "phase4-check"}))
        waiting: dict[str, asyncio.Future] = {}
        statuses: asyncio.Queue = asyncio.Queue()

        async def receive() -> None:
            async for raw in ws:
                message = json.loads(raw)
                body = message["body"]
                if message["type"] == "snapshot":
                    run.tick = body["tick"] if "tick" in body else message["tick"]
                    run.time_text = body["time_text"]
                    run.villagers = [v["id"] for v in body["villagers"]]
                    if run.start_tick is None:
                        run.start_tick = run.tick
                elif message["type"] == "villager_detail" and body.get("re") in waiting:
                    waiting.pop(body["re"]).set_result(body)
                elif message["type"] == "command_status":
                    await statuses.put(body)

        async def inspect(villager_id: str) -> dict:
            future = asyncio.get_running_loop().create_future()
            message = envelope("inspect", {"villager_id": villager_id})
            waiting[json.loads(message)["id"]] = future
            await ws.send(message)
            return await asyncio.wait_for(future, 30)

        async def give_order() -> None:
            run.order = {"given": run.time_text}
            await ws.send(envelope("command", {"text": ORDER, "scope": {"all": True}}))
            while True:
                status = await asyncio.wait_for(statuses.get(), 900)
                run.order.setdefault("statuses", []).append(status["status"])
                if status["status"] == "planned":
                    run.order["plan"] = status.get("summary", "")
                    await ws.send(envelope("command_confirm", {"command_id": status["command_id"], "confirmed": True}))
                elif status["status"] in ("carried_out", "failed", "cancelled"):
                    run.order |= {"end": status["status"], "detail": status.get("detail", ""), "at": run.time_text}
                    return

        receiver = asyncio.create_task(receive())
        try:
            while not run.finished():
                await asyncio.sleep(2)
                if receiver.done():
                    receiver.result()  # raises what ended it
                    return
                if not run.time_text:
                    continue
                today = day_of(run.time_text)
                if clock(run.time_text) >= "12:00" and today not in run.noon_done:
                    run.noon_done.add(today)
                    seen = run.inspected.setdefault(today, {})
                    for villager_id in run.villagers:
                        detail = (await inspect(villager_id)).get("villager", {})
                        seen[villager_id] = {
                            field: bool(detail.get(field))
                            for field in ("thought", "memories", "reflection", "relationships", "trust")
                        }
                if not run.order and clock(run.time_text) >= run.args.order_at:
                    await give_order()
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
            print(f"<!-- connection lost at {run.time_text or '?'}: {e!r}; reconnecting -->", flush=True)
            await asyncio.sleep(10)
    stats.cancel()


def thoughts_since(log: Path, started_at: str) -> list[dict]:
    entries = []
    for path in sorted(log.parent.glob(log.name + "*"), reverse=True):
        for line in path.read_text(encoding="utf-8").splitlines():
            entry = json.loads(line)
            if entry["at"] >= started_at:
                entries.append(entry)
    return sorted(entries, key=lambda e: e["at"])


def report(run: Run) -> str:
    entries = thoughts_since(run.args.thought_log, run.started_at)
    thoughts = [e for e in entries if e.get("kind", "thought") == "thought"]
    per_day: dict[str, dict[str, dict[str, int]]] = defaultdict(lambda: defaultdict(lambda: defaultdict(int)))
    for e in thoughts:
        request = e["request"]
        kind = request["trigger"]["kind"]
        ok = e["failure"] is None
        cell = per_day[day_of(request["situation"]["time_text"])][request["villager"]["id"]]
        cell[f"{kind}_{'ok' if ok else 'failed'}"] += 1
        if kind == "meeting" and ok and e["answer"].get("summary"):
            cell["meeting_summary"] += 1
        if kind == "command" and ok:
            cell[f"answer_{e['answer'].get('response')}"] += 1

    db = sqlite3.connect(f"file:{run.args.memory_db}?mode=ro", uri=True)
    talks = db.execute(
        "SELECT event_id, COUNT(DISTINCT villager_id), MIN(text) FROM memories"
        " WHERE kind = 'talk' AND tick BETWEEN ? AND ? GROUP BY event_id",
        (run.start_tick, run.end_tick),
    ).fetchall()
    did = dict(
        db.execute(
            "SELECT villager_id, COUNT(*) FROM memories"
            " WHERE kind = 'did' AND tick BETWEEN ? AND ? GROUP BY villager_id",
            (run.start_tick, run.end_tick),
        ).fetchall()
    )
    reflections = dict(
        db.execute(
            "SELECT villager_id, COUNT(*) FROM reflections WHERE tick BETWEEN ? AND ? GROUP BY villager_id",
            (run.start_tick, run.end_tick),
        ).fetchall()
    )

    out = [
        f"**Phase 4 check**: {run.args.days} game days, ticks {run.start_tick} to {run.tick}, "
        f"real {run.started_at[:16]} to {datetime.now(UTC).isoformat()[:16]} UTC, {run.reconnects} reconnects\n"
    ]
    out.append("| Game day | Villager | Plans | Reflections | Meetings (with summary) | Failed |")
    out.append("| --- | --- | --- | --- | --- | --- |")
    for day in sorted(per_day):
        for villager_id in sorted(per_day[day]):
            c = per_day[day][villager_id]
            failed = sum(v for k, v in c.items() if k.endswith("_failed"))
            out.append(
                f"| {day} | {villager_id} | {c['morning_plan_ok']} | {c['evening_reflection_ok']} | "
                f"{c['meeting_ok']} ({c['meeting_summary']}) | {failed} |"
            )
    both = sum(1 for _, n, text in talks if n >= 2 and ": " in text)
    out.append(f"\n- **Talks:** {len(talks)} remembered; {both} with a summary line in both villagers' memories.")
    out.append(f"- **Plans followed** (`did` memories): {dict(sorted(did.items()))}")
    out.append(f"- **Reflections stored:** {dict(sorted(reflections.items()))}")
    for day, seen in run.inspected.items():
        full = [v for v, f in seen.items() if f["thought"] and f["memories"] and f["reflection"]]
        out.append(
            f"- **Inspector at noon, {day}:** {len(full)} of {len(seen)} showed a thought, memories and a reflection."
        )
    answers = defaultdict(int)
    for day in per_day.values():
        for c in day.values():
            for k, v in c.items():
                if k.startswith("answer_"):
                    answers[k[7:]] += v
    out.append(f"- **Unreasonable order** {run.order}; answers: {dict(answers)}")
    if run.stats:
        peak = max(s["thoughts_per_minute"] for s in run.stats)
        out.append(
            f"- **Budget** (/v1/stats, 10-minute windows, {len(run.stats)} samples): peak {peak} thoughts/min, "
            f"largest queue {max(s['queue'] for s in run.stats)}, "
            f"dropped {sum(1 for s in run.stats if s['dropped'])} windows with drops, "
            f"model {min((s['average_llm_seconds'] or 0) for s in run.stats):.1f}–"
            f"{max((s['average_llm_seconds'] or 0) for s in run.stats):.1f} s per thought."
        )
    out.append(f"- **Thoughts in the log:** {len(thoughts)}, failed {sum(1 for e in thoughts if e['failure'])}.")
    return "\n".join(out)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--days", type=int, default=3)
    parser.add_argument("--order-at", default="22:30", help="game time for the unreasonable order (HH:MM)")
    parser.add_argument("--client", default=CLIENT)
    parser.add_argument("--stats", default=STATS)
    parser.add_argument("--memory-db", type=Path, default=HOME / "memory/memory.sqlite")
    parser.add_argument("--thought-log", type=Path, default=HOME / "thoughts/thoughts.jsonl")
    run = Run(parser.parse_args())
    started = time.monotonic()
    asyncio.run(drive(run))
    print(report(run))
    print(f"\n<!-- {time.monotonic() - started:.0f} s -->")


if __name__ == "__main__":
    main()
