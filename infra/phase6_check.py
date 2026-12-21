"""Phase 6's "done when" on the staging world (decision 0035). Not run in CI: it
needs the real world, brain and model, and takes about 6 real hours.

    uv run --frozen python -u infra/phase6_check.py --days 3 --recap | tee phase6.md

Over --days game days it checks that villagers put requests on the board, that Graeson's
yes, no and build it reach everyone who asked, that a build it has all its GitHub issue
needs, and that the map has what the panel draws. With --recap it also comes back once, as
someone who was away for 7 game hours, and waits for the recap.

It only reads: the world as a client, the brain's memory file, thought log and /v1/stats, and
GitHub's issues. The recap costs one thought. It never answers a request, since those are Graeson's.
When the board has what he needs for the answers that are left, it prints a line that starts
with "<!-- READY FOR GRAESON". At the end it prints a Markdown report, and exits with 1 if
any part failed.
"""

import argparse
import asyncio
import itertools
import json
import math
import re
import sqlite3
import subprocess
import sys
import time
import urllib.request
from collections import Counter
from contextlib import closing
from datetime import UTC, datetime
from pathlib import Path

import websockets

HOME = Path.home() / "godworld-staging"
CLIENT = "ws://127.0.0.1:8770/v1/client"
STATS = "http://127.0.0.1:8765/v1/stats"
STATS_EVERY_S = 60
REPO = "gwbrickner/god-world"
OWNER = "gwbrickner"
LABEL = "villager-request"
DAY = 1440
HOUR = 60
AWAY = 7 * HOUR
RECAP_WAIT_S = 600
MAX_LINE = 160  # of a memory

# What the askers remember (sim/memories.gd).
MEMORIES = {
    "yes": "The god said yes to {}",
    "no": "The god said no to {}",
    "build_it": "The god will make {}",
}
UNSURE = "no, or closed by itself"

ids = (f"p6-{n}" for n in itertools.count(1))


def envelope(kind: str, body: dict) -> str:
    return json.dumps({"v": 1, "type": kind, "id": next(ids), "tick": 0, "body": body})


def note(text: str) -> None:
    print(f"<!-- {text} -->", flush=True)


def names(askers: list[dict]) -> str:
    return ", ".join(asker["name"] for asker in askers)


class Tracker:
    """What the snapshots showed. Pure, so it's tested without a world."""

    def __init__(self) -> None:
        self.world_id = ""
        self.start_tick: int | None = None
        self.tick = 0
        self.time_text = ""
        self.board: dict[str, dict] = {}  # what's on it now, by id
        self.posted: list[dict] = []
        self.answers: list[dict] = []
        self.closed: list[str] = []  # the ids of those that left without an answer
        self.project_ids: set[str] = set()
        self.radius = 0.0
        self.places: dict[str, dict] = {}
        self.map_problems: dict[str, str] = {}  # one line for each thing that's wrong
        self.positions = 0
        self.is_ready = False  # whether Graeson can give the answers that are left

    def welcome(self, body: dict) -> None:
        if self.world_id and body["world_id"] != self.world_id:
            raise SystemExit(f"this is another world now: {body['world_id']}, not {self.world_id}")
        self.world_id = body["world_id"]

    def world_static(self, body: dict) -> None:
        self.radius = body.get("island_radius", 0)
        self.places = {place["id"]: place for place in body.get("places", [])}
        for place in self.places.values():
            self._check_position(place["id"], place)

    def snapshot(self, tick: int, body: dict) -> list[str]:
        """Returns what to tell whoever is watching."""
        is_first = self.start_tick is None
        if is_first:
            self.start_tick = tick
        before, self.tick = self.tick, tick
        self.time_text = body["time_text"]
        jobs = {v["id"]: v.get("job") for v in body["villagers"]}
        for villager in body["villagers"]:
            self._check_position(villager["id"], villager)
            self.positions += 1
        for place in body.get("resources", {}):
            if place not in self.places:
                self.map_problems[place] = f"{place} has goods, but isn't on the map"

        lines = []
        projects = {p["id"]: p["building"] for p in body.get("projects", [])}
        started = Counter(building for id_, building in projects.items() if id_ not in self.project_ids)
        self.project_ids |= set(projects)
        board = {request["id"]: request for request in body.get("requests", [])}
        for id_, request in board.items():
            if id_ not in self.board:
                asker = request["askers"][0]
                entry = {
                    "request": request,
                    "at": self.time_text,
                    "is_scholar": jobs.get(asker["villager_id"]) == "scholar",
                }
                entry["was_there"] = is_first
                self.posted.append(entry)
                lines.append(f"on the board: {request['title']}, from {asker['name']}")
        for id_, old in self.board.items():
            answer = self._answer(old, board.get(id_), started, before // HOUR != tick // HOUR)
            if answer is None:
                continue
            if not answer:
                self.closed.append(id_)
                continue
            # The newest version that was still open says who had asked by then.
            self.answers.append({"answer": answer, "request": old, "at": self.time_text})
            lines.append(f"{answer}: {old['title']}")
        self.board = board
        is_ready = self._can_get_the_rest()
        if is_ready and not self.is_ready:
            lines.append(f"READY FOR GRAESON: still to give: {', '.join(self.missing())}. {self._open_text()}")
        self.is_ready = is_ready
        return lines

    def missing(self) -> list[str]:
        given = {answer["answer"] for answer in self.answers}
        return [answer for answer in MEMORIES if answer not in given]

    def _check_position(self, id_: str, thing: dict) -> None:
        x, z = thing.get("x"), thing.get("z")
        if not isinstance(x, int | float) or not isinstance(z, int | float):
            self.map_problems[id_] = f"{id_} has no position"
        elif not math.hypot(x, z) <= self.radius:
            self.map_problems[id_] = f"{id_} was off the island at {x:.1f}, {z:.1f}"

    @staticmethod
    def _answer(old: dict, new: dict | None, started: Counter, is_new_hour: bool) -> str | None:
        """None if nothing happened, and "" if it left without an answer.

        A yes to a building starts it at once. Buildings that nobody answered in time close as an
        hour begins, which looks like a no: the askers' memories tell those apart in the end.
        """
        if new is not None:
            return "build_it" if (old["status"], new["status"]) == ("open", "being_made") else None
        if old["status"] != "open":
            return ""
        if old["kind"] == "building" and started[old["building"]]:
            started[old["building"]] -= 1
            return "yes"
        return UNSURE if old["kind"] == "building" and is_new_hour else "no"

    def _can_get_the_rest(self) -> bool:
        still_open = [request for request in self.board.values() if request["status"] == "open"]
        missing = self.missing()
        return (
            bool(missing)
            and len(still_open) >= len(missing)
            and ("yes" not in missing or any(request["can_grant"] for request in still_open))
            and ("build_it" not in missing or any(request["kind"] == "idea" for request in still_open))
        )

    def _open_text(self) -> str:
        titles = [f"{r['title']} ({r['kind']})" for r in self.board.values() if r["status"] == "open"]
        return f"Open: {'; '.join(titles)}"


def expected_memory(answer: str, request: dict) -> str:
    title = request["title"]
    if request["kind"] == "building":
        title = "the " + re.sub(r"^An? ", "", title)
    return MEMORIES[answer].format(title)[:MAX_LINE]


def who_remembers(memory_db: Path, world_id: str, text: str, since: int) -> set[str]:
    with closing(sqlite3.connect(f"file:{memory_db}?mode=ro", uri=True)) as db:
        rows = db.execute(
            "SELECT villager_id FROM memories WHERE world_id = ? AND kind = 'god' AND text = ? AND tick >= ?",
            (world_id, text, since),
        ).fetchall()
    return {row[0] for row in rows}


def settle_unsure(seen: Tracker, memory_db: Path) -> None:
    """A building that left as an hour began got a no if anyone remembers one, and else it closed by itself."""
    for answer in [a for a in seen.answers if a["answer"] == UNSURE]:
        text = expected_memory("no", answer["request"])
        if who_remembers(memory_db, seen.world_id, text, seen.start_tick or 0):
            answer["answer"] = "no"
        else:
            seen.answers.remove(answer)
            seen.closed.append(answer["request"]["id"])


def issue_text_problems(request: dict, world_id: str) -> list[str]:
    lines = request.get("issue_text", "").split("\n")
    wanted = {
        "who asked": lambda line: line.startswith(request["askers"][0]["name"]) and "asked for: " in line,
        "why": lambda line: line == f"Why: {request['reason']}",
        "the village": lambda line: re.match(r"Village: \S", line),
        "the era": lambda line: re.match(r"Era: \S", line),
        "the request line": lambda line: line == f"request: {world_id}/{request['id']}",
    }
    return [what for what, is_it in wanted.items() if not any(is_it(line) for line in lines)]


def open_issues() -> list[dict] | None:
    """The open issues for villagers' requests, by the repo's owner only. None if GitHub can't be asked."""
    command = ["gh", "issue", "list", "-R", REPO, "--state", "open", "--label", LABEL, "--author", OWNER]
    command += ["--limit", "200", "--json", "number,body"]
    try:
        return json.loads(subprocess.run(command, capture_output=True, text=True, check=True, timeout=60).stdout)
    except (OSError, ValueError, subprocess.SubprocessError):
        return None


def idea_thoughts(thought_log: Path, started_at: str) -> str:
    """What came of the scholars' thoughts since the run began."""
    counts: Counter = Counter()
    for path in thought_log.parent.glob(thought_log.name + "*"):
        for line in path.read_text(encoding="utf-8").splitlines():
            entry = json.loads(line)
            if entry["at"] < started_at or entry["request"].get("trigger", {}).get("kind") != "idea":
                continue
            counts[
                "failed" if entry["failure"] else "with an idea" if entry["answer"].get("idea") else "without one"
            ] += 1
    return ", ".join(f"{count} {what}" for what, count in counts.items()) or "none"


Row = tuple[str, bool, str]


def results(seen: Tracker, memory_db: Path, issues: list[dict] | None, recap: dict | None) -> list[Row]:
    """Each part of the done-when: (what, passed, the numbers). `recap` is None if it wasn't asked for."""
    settle_unsure(seen, memory_db)
    new = [entry for entry in seen.posted if not entry["was_there"]]
    ideas = [e for e in new if e["request"]["kind"] == "idea" and e["is_scholar"]]
    posted = [
        f"{e['request']['title']} ({e['request']['kind']}, {e['request']['askers'][0]['name']}"
        f"{', scholar' if e['is_scholar'] else ''}, {'there from the start' if e['was_there'] else e['at']})"
        for e in seen.posted
    ]
    answered = [f"{a['answer']}: {a['request']['title']} ({a['at']})" for a in seen.answers]

    forgot, told = [], 0
    for answer in seen.answers:
        text = expected_memory(answer["answer"], answer["request"])
        remember = who_remembers(memory_db, seen.world_id, text, seen.start_tick or 0)
        missing = [a for a in answer["request"]["askers"] if a["villager_id"] not in remember]
        told += len(answer["request"]["askers"]) - len(missing)
        if missing:
            forgot.append(f"{answer['request']['title']}: {names(missing)}")

    builds = [a["request"] for a in seen.answers if a["answer"] == "build_it"]
    build_lines, is_build_ok = [], bool(builds)
    for request in builds:
        problems = issue_text_problems(request, seen.world_id)
        is_build_ok = is_build_ok and not problems
        line = f"request: {seen.world_id}/{request['id']}"
        if issues is None:
            found = "couldn't look for an issue"
        else:
            numbers = [f"#{issue['number']}" for issue in issues if line in issue["body"].splitlines()]
            found = f"issue {', '.join(numbers)}" if numbers else "no open issue"
        build_lines.append(f"{request['title']}: {'lacks ' + ', '.join(problems) if problems else 'complete'}; {found}")

    is_map_ok = seen.radius > 0 and bool(seen.places) and seen.positions > 0 and not seen.map_problems
    rows = [
        ("Villagers put requests on the board", bool(new), "; ".join(posted) or "none"),
        ("A scholar puts an idea on it", bool(ideas), f"{len(ideas)} during the run"),
        (
            "Graeson says yes, no and build it",
            not seen.missing(),
            f"{'; '.join(answered) or 'none'}; still missing: {', '.join(seen.missing()) or 'none'}; "
            f"left without an answer: {len(seen.closed)}",
        ),
        (
            "Everyone who asked or backed it remembers the answer",
            bool(seen.answers) and not forgot,
            f"{told} remember; don't: {'; '.join(forgot) or 'nobody'}",
        ),
        ("A build it has all its issue needs", is_build_ok, "; ".join(build_lines) or "no build it"),
        (
            "The map has the island, the places and everyone on it",
            is_map_ok,
            f"radius {seen.radius:g}, {len(seen.places)} places, {seen.positions} villager positions; "
            f"wrong: {'; '.join(list(seen.map_problems.values())[:10]) or 'nothing'}",
        ),
    ]
    if recap is not None:
        text = (
            f"after {recap['seconds']:.0f} s: {recap['text']}"
            if "text" in recap
            else recap.get("problem", "never tried")
        )
        rows.append(("Someone who was away gets a recap", "text" in recap, text))
    return rows


class Run:
    def __init__(self, args: argparse.Namespace) -> None:
        self.args = args
        self.started_at = datetime.now(UTC).isoformat(timespec="milliseconds")
        self.seen = Tracker()
        self.reconnects = 0
        self.recap: dict | None = {} if args.recap else None
        self.stats: list[dict] = []  # 10-minute windows
        self.days: dict[str, dict[str, int]] = {}  # game day -> villager id -> thoughts done

    def finished(self) -> bool:
        start = self.seen.start_tick
        return start is not None and self.seen.tick >= start + self.args.days * DAY


async def session(run: Run) -> None:
    """One connection, until the world goes away or the run is over."""
    async with websockets.connect(run.args.client, max_size=None) as ws:
        await ws.send(envelope("hello", {"client_version": "phase6-check"}))
        async for raw in ws:
            message = json.loads(raw)
            if message["type"] == "welcome":
                run.seen.welcome(message["body"])
            elif message["type"] == "world_static":
                run.seen.world_static(message["body"])
            elif message["type"] == "snapshot":
                for line in run.seen.snapshot(message["tick"], message["body"]):
                    note(f"{run.seen.time_text}: {line}" if not line.startswith("READY") else line)
                if run.finished():
                    return


async def come_back(run: Run) -> None:
    """Halfway through, connects as a panel that was last here 7 game hours ago."""
    if run.recap is None:
        return
    while run.seen.start_tick is None or run.seen.tick < max(AWAY, run.seen.start_tick + run.args.days * DAY // 2):
        await asyncio.sleep(0.5)
    since = run.seen.tick - AWAY
    started = time.monotonic()
    try:
        async with asyncio.timeout(run.args.recap_wait), websockets.connect(run.args.client, max_size=None) as ws:
            await ws.send(
                envelope("hello", {"client_version": "phase6-check", "kind": "panel", "last_seen_tick": since})
            )
            async for raw in ws:
                message = json.loads(raw)
                if message["type"] == "recap":
                    run.recap |= {"text": message["body"]["text"], "seconds": time.monotonic() - started}
                    return
        run.recap["problem"] = "the world closed the connection"
    except TimeoutError:
        run.recap["problem"] = f"none came within {run.args.recap_wait:g} s"
    except (OSError, websockets.WebSocketException) as e:
        run.recap["problem"] = f"lost the connection: {e!r}"


async def sample_stats(run: Run) -> None:
    def read() -> dict:
        with urllib.request.urlopen(run.args.stats, timeout=10) as response:
            return json.load(response)

    while True:
        try:
            stats = await asyncio.to_thread(read)
            run.stats.append(stats["last_minutes"]["10"])
            run.days |= stats["days"]
        except (OSError, ValueError, KeyError):
            pass  # the brain may be restarting
        await asyncio.sleep(STATS_EVERY_S)


def thinking(stats: list[dict], days: dict[str, dict[str, int]]) -> list[str]:
    """How long thoughts waited and took, and who thought how often (decision 0034)."""
    if not stats:
        return ["- **Thinking:** /v1/stats couldn't be read."]

    def average(values: list[float | None]) -> str:
        known = [value for value in values if value is not None]
        return f"{sum(known) / len(known):.1f} s" if known else "none"

    longest = max((s["longest_wait_seconds"] or 0 for s in stats), default=0)
    lines = [
        f"- **Waiting for a turn** ({len(stats)} samples of 10-minute windows): average "
        f"{average([s['average_wait_seconds'] for s in stats])}, longest {longest:.1f} s",
        "- **Seconds per thought:** "
        + ", ".join(
            f"{depth} {average([s['average_llm_seconds_by_depth'][depth] for s in stats])}"
            for depth in ("normal", "deep")
        ),
    ]
    for day, counts in sorted(days.items(), key=lambda entry: int(entry[0])):
        who = ", ".join(f"{villager} {count}" for villager, count in sorted(counts.items()))
        lines.append(f"- **Thoughts on day {day}:** {who}")
    return lines


async def drive(run: Run) -> None:
    recap = asyncio.create_task(come_back(run))
    stats = asyncio.create_task(sample_stats(run))
    while not run.finished():
        try:
            await session(run)
        except (OSError, websockets.WebSocketException, TimeoutError) as e:
            reason = repr(e)
        else:
            reason = "closed"
        if not run.finished():
            run.reconnects += 1
            note(f"connection lost at {run.seen.time_text or '?'}: {reason}; reconnecting")
            await asyncio.sleep(run.args.retry_seconds)
    await recap
    stats.cancel()


def report(run: Run, rows: list[Row]) -> str:
    seen = run.seen
    is_passed = all(ok for _, ok, _ in rows)
    out = [
        f"**Phase 6 check: {'passed' if is_passed else 'not passed'}.** {run.args.days} game days, "
        f"ticks {seen.start_tick} to {seen.tick}, real {run.started_at[:16]} to "
        f"{datetime.now(UTC).isoformat()[:16]} UTC, {run.reconnects} reconnects\n",
        "| Part | Result | Numbers |",
        "| --- | --- | --- |",
    ]
    # What villagers wrote mustn't break the table.
    out += [
        f"| {what} | {'yes' if ok else 'no'} | {' '.join(text.split()).replace('|', '/')} |" for what, ok, text in rows
    ]
    if run.recap is None:
        out.append("\n- **Recap:** not checked (no `--recap`).")
    out.append(f"\n- **Scholars' thoughts:** {idea_thoughts(run.args.thought_log, run.started_at)}")
    out += thinking(run.stats, run.days)
    return "\n".join(out)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--days", type=float, default=3)
    parser.add_argument("--recap", action="store_true", help="also come back once after 7 game hours away")
    parser.add_argument("--recap-wait", type=float, default=RECAP_WAIT_S, help="real seconds to wait for the recap")
    parser.add_argument("--client", default=CLIENT, help="the world's client address")
    parser.add_argument("--stats", default=STATS, help="the brain's stats address")
    parser.add_argument("--retry-seconds", type=float, default=10, help="between tries to reconnect")
    parser.add_argument("--memory-db", type=Path, default=HOME / "memory/memory.sqlite")
    parser.add_argument("--thought-log", type=Path, default=HOME / "thoughts/thoughts.jsonl")
    run = Run(parser.parse_args())
    if not run.args.memory_db.exists():
        sys.exit(f"no memory file at {run.args.memory_db}")  # better now than after 6 hours
    started = time.monotonic()
    asyncio.run(drive(run))
    rows = results(run.seen, run.args.memory_db, open_issues(), run.recap)
    print(report(run, rows))
    note(f"{time.monotonic() - started:.0f} s")
    sys.exit(0 if all(ok for _, ok, _ in rows) else 1)


if __name__ == "__main__":
    main()
