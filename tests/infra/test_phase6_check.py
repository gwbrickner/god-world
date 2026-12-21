"""infra/phase6_check.py, on made-up snapshots and against a stand-in world (the check itself needs staging)."""

import argparse
import asyncio
import importlib.util
import json
import sys
from pathlib import Path

import pytest
import websockets
from godworld_brain.memory import MemoryStore

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("phase6_check", ROOT / "infra/phase6_check.py")
phase6 = importlib.util.module_from_spec(spec)
spec.loader.exec_module(phase6)

W = "w-1"
ANA = {"villager_id": "ana", "name": "Ana Reed"}
TOM = {"villager_id": "tom", "name": "Tom Holt"}
STATIC = {"island_radius": 60, "places": [{"id": "well", "x": 0, "z": 0}, {"id": "forest_1", "x": 30, "z": 5}]}


def building(id_="request-1", status="open", askers=(TOM,)) -> dict:
    about = {"kind": "building", "title": "A storehouse", "building": "storehouse", "reason": "Logs!"}
    return about | {"id": id_, "status": status, "can_grant": True, "askers": list(askers)}


def idea(id_="request-2", status="open", askers=(ANA,)) -> dict:
    lines = ["Ana Reed (scholar) asked for: a bell", "Why: We get lost.", "Village: the first village"]
    lines += ["Era: medieval", f"request: {W}/{id_}"]
    about = {"kind": "idea", "title": "a bell", "reason": "We get lost.", "issue_text": "\n\n".join(lines)}
    return about | {"id": id_, "status": status, "can_grant": False, "askers": list(askers)}


def snap(tick: int, *requests: dict, projects=(), x: float = 1.0) -> dict:
    return {
        "time_text": f"tick {tick}",
        "villagers": [{"id": "ana", "x": x, "z": 0, "job": "scholar"}, {"id": "tom", "x": 0, "z": 1}],
        "resources": {"forest_1": 40},
        "projects": [{"id": p, "building": "storehouse"} for p in projects],
        "requests": list(requests),
    }


# One of each answer: request-1 yes, request-2 build it, request-3 no.
THREE = (building(), idea(askers=(ANA, TOM)), idea("request-3"))
STORY = [
    (5, snap(5)),
    (10, snap(10, *THREE)),
    (11, snap(11, THREE[1], THREE[2], projects=["site-1"])),
    (12, snap(12, idea(status="being_made", askers=(ANA, TOM)), THREE[2], projects=["site-1"])),
    (13, snap(13, idea(status="being_made", askers=(ANA, TOM)), projects=["site-1"])),
]


@pytest.fixture
def memory_db(tmp_path) -> Path:
    path = tmp_path / "memory.sqlite"
    store = MemoryStore(path)
    lines = [("The god said yes to the storehouse", ["tom"]), ("The god will make a bell", ["ana", "tom"])]
    lines.append(("The god said no to a bell", ["ana"]))
    for number, (text, who) in enumerate(lines):
        event = {"event_id": f"e{number}", "villager_ids": who, "kind": "god", "text": text, "importance": 0.8}
        store.add_event(W, event, 11 + number)
    store.close()
    return path


def watch(story=STORY, static=STATIC):
    seen = phase6.Tracker()
    seen.welcome({"world_id": W})
    seen.world_static(static)
    lines = [line for tick, body in story for line in seen.snapshot(tick, body)]
    return seen, lines


def failed(rows) -> list[str]:
    return [what for what, ok, _ in rows if not ok]


def test_the_whole_story_passes(memory_db):
    seen, _ = watch()
    issue = {"number": 7, "body": f"Hello\r\nrequest: {W}/request-2\r\n"}
    rows = phase6.results(seen, memory_db, [issue], {"text": "All quiet.", "seconds": 30.0})
    assert failed(rows) == []
    assert [(a["answer"], a["request"]["id"]) for a in seen.answers] == [
        ("yes", "request-1"),
        ("build_it", "request-2"),
        ("no", "request-3"),
    ]
    assert "complete; issue #7" in dict((what, text) for what, _, text in rows)["A build it has all its issue needs"]


def test_it_says_when_graeson_can_answer():
    _, lines = watch()
    ready = [line for line in lines if line.startswith("READY FOR GRAESON")]
    assert len(ready) == 1
    assert "yes, no, build_it" in ready[0]
    _, lines = watch([(5, snap(5)), (10, snap(10, building(), building("request-9"), building("request-8")))])
    assert not [line for line in lines if line.startswith("READY")], "there's nothing to say build it to"


def test_nothing_happening_fails(memory_db):
    seen, _ = watch([(5, snap(5)), (6, snap(6))])
    assert len(failed(phase6.results(seen, memory_db, [], {}))) == 6, "all but the map"


def test_what_was_there_already_is_not_new(memory_db):
    seen, _ = watch(STORY[1:])
    rows = phase6.results(seen, memory_db, [], None)
    assert failed(rows) == ["Villagers put requests on the board", "A scholar puts an idea on it"]


def test_an_idea_counts_only_from_a_scholar(memory_db):
    seen, _ = watch([(5, snap(5)), (6, snap(6, idea(askers=(TOM,))))])
    assert "A scholar puts an idea on it" in failed(phase6.results(seen, memory_db, [], None))


def test_someone_who_does_not_remember_fails(memory_db):
    story = [(tick, json.loads(json.dumps(body))) for tick, body in STORY]
    story[1][1]["requests"][0]["askers"].append(ANA)  # she wasn't told about the storehouse
    seen, _ = watch(story)
    rows = phase6.results(seen, memory_db, [], None)
    assert failed(rows) == ["Everyone who asked or backed it remembers the answer"]
    assert "A storehouse: Ana Reed" in dict((what, text) for what, _, text in rows)[failed(rows)[0]]


def test_a_building_that_closes_by_itself_is_no_answer(memory_db):
    seen, _ = watch([(5, snap(5)), (59, snap(59, building())), (60, snap(60))])
    phase6.settle_unsure(seen, memory_db)
    assert (seen.answers, seen.closed) == ([], ["request-1"])


def test_a_no_as_the_hour_begins_counts(memory_db):
    store = MemoryStore(memory_db)
    event = {"event_id": "no", "villager_ids": ["tom"], "kind": "god", "importance": 0.8}
    store.add_event(W, event | {"text": "The god said no to the storehouse"}, 60)
    store.close()
    seen, _ = watch([(5, snap(5)), (59, snap(59, building())), (60, snap(60))])
    phase6.settle_unsure(seen, memory_db)
    assert [a["answer"] for a in seen.answers] == ["no"]


def test_a_request_that_got_made_is_no_answer():
    seen, _ = watch([(5, snap(5, idea(status="being_made"))), (6, snap(6))])
    assert (seen.answers, seen.closed) == ([], ["request-2"])


@pytest.mark.parametrize("gone", ["Ana Reed (scholar) asked", "Why: ", "Village: ", "Era: ", "request: "])
def test_an_issue_that_lacks_something_is_said(gone):
    request = idea()
    request["issue_text"] = "\n".join(line for line in request["issue_text"].split("\n") if not line.startswith(gone))
    assert len(phase6.issue_text_problems(request, W)) == 1


def test_the_map(memory_db):
    def problems(**change) -> str:
        seen, _ = watch(**change)
        return dict((what, text) for what, ok, text in phase6.results(seen, memory_db, [], None) if not ok).get(
            "The map has the island, the places and everyone on it", ""
        )

    assert problems() == ""
    assert "ana was off the island" in problems(story=[(5, snap(5, x=61))])
    assert "ana has no position" in problems(story=[(5, snap(5, x=None))])
    assert "forest_1 has goods" in problems(static=STATIC | {"places": STATIC["places"][:1]})


def test_another_world_stops_the_check():
    seen, _ = watch()
    with pytest.raises(SystemExit, match="another world"):
        seen.welcome({"world_id": "w-2"})


def test_scholars_thoughts_since_the_start(tmp_path):
    def entry(at: str, kind: str, answer: dict | None) -> str:
        failure = None if answer else "no"
        request = {"trigger": {"kind": kind}}
        return json.dumps({"at": at, "request": request, "answer": answer, "failure": failure})

    log = tmp_path / "thoughts.jsonl"
    lines = [entry("1", "idea", {"idea": None}), entry("3", "idea", {"idea": {"title": "a bell"}})]
    lines += [entry("4", "idea", None), entry("4", "meeting", None), json.dumps({"at": "5", "request": {"text": "go"}})]
    log.write_text("\n".join(lines) + "\n")
    assert phase6.idea_thoughts(log, "2") == "1 with an idea, 1 failed"


def run_against_a_world(tmp_path, memory_db, recap_text: str | None):
    """Plays the story to the check, and drops its connection once on the way."""
    hellos = []

    async def play(ws) -> None:
        def message(kind: str, body: dict, tick: int = 0) -> str:
            return json.dumps({"v": 1, "type": kind, "id": "sim-1", "tick": tick, "body": body})

        hello = json.loads(await ws.recv())["body"]
        hellos.append(hello)
        await ws.send(message("welcome", {"world_id": W}))
        if "last_seen_tick" in hello:
            if recap_text is not None:
                await ws.send(message("recap", {"since_tick": hello["last_seen_tick"], "text": recap_text}))
            await ws.wait_closed()
            return
        await ws.send(message("world_static", STATIC))
        is_first = len(hellos) == 1
        for tick, body in STORY[:2] if is_first else STORY[2:]:
            await ws.send(message("snapshot", body, tick + 1000))
        if not is_first:
            await asyncio.sleep(1)  # so that the recap comes while the world still runs
            await ws.send(message("snapshot", STORY[-1][1], 1005 + phase6.DAY))
            await ws.wait_closed()

    async def scenario():
        async with websockets.serve(play, "127.0.0.1", 0) as server:
            port = server.sockets[0].getsockname()[1]
            args = argparse.Namespace(days=1, recap=True, recap_wait=0.5, retry_seconds=0.01)
            args.stats = "http://127.0.0.1:1/v1/stats"  # nobody's there
            args.client, args.thought_log = f"ws://127.0.0.1:{port}", tmp_path / "thoughts.jsonl"
            run = phase6.Run(args)
            async with asyncio.timeout(20):
                await phase6.drive(run)
            return run

    run = asyncio.run(scenario())
    return run, phase6.results(run.seen, memory_db, None, run.recap), hellos


def test_a_run_over_two_connections(tmp_path, memory_db, capsys, monkeypatch):
    monkeypatch.setattr(phase6, "who_remembers", lambda *_: {"ana", "tom"})  # the ticks are later here
    run, rows, hellos = run_against_a_world(tmp_path, memory_db, "It | was\nquiet.")
    assert failed(rows) == []
    assert run.reconnects == 1
    assert [h["last_seen_tick"] for h in hellos if "last_seen_tick" in h] == [run.seen.tick - phase6.AWAY]
    assert "<!-- READY FOR GRAESON" in capsys.readouterr().out
    text = phase6.report(run, rows)
    assert "**Phase 6 check: passed.**" in text
    assert "It / was quiet." in text
    assert "/v1/stats couldn't be read" in text


def test_how_the_thoughts_went():
    def window(wait: float | None, longest: float | None, normal: float | None, deep: float | None) -> dict:
        return {
            "average_wait_seconds": wait,
            "longest_wait_seconds": longest,
            "average_llm_seconds_by_depth": {"normal": normal, "deep": deep},
        }

    stats = [window(10, 40, 15, None), window(None, None, None, None), window(20, 90.25, 17, 33)]
    lines = phase6.thinking(stats, {"10": {"tom": 4}, "9": {"tom": 5, "ana": 6}})
    assert "average 15.0 s, longest 90.2 s" in lines[0]
    assert "normal 16.0 s, deep 33.0 s" in lines[1]
    assert lines[2:] == ["- **Thoughts on day 9:** ana 6, tom 5", "- **Thoughts on day 10:** tom 4"]
    assert "normal none, deep none" in phase6.thinking([stats[1]], {})[1]


def test_the_stats_it_reads_are_the_brains():
    from godworld_brain.stats import Stats, Thinker

    stats = Stats()
    stats.add_wait(2)
    stats.add("ok", 3, Thinker("mira", 1, "deep"))
    lines = phase6.thinking([stats.report()["10"]], stats.report_days())
    assert "longest 2.0 s" in lines[0]
    assert "deep 3.0 s" in lines[1]
    assert lines[2].endswith("mira 1")


def test_no_recap_fails(tmp_path, memory_db):
    _, rows, _ = run_against_a_world(tmp_path, memory_db, None)
    assert "Someone who was away gets a recap" in failed(rows)


def test_a_missing_memory_file_is_said_at_once(tmp_path, monkeypatch):
    monkeypatch.setattr(sys, "argv", ["phase6_check.py", "--memory-db", str(tmp_path / "nope")])
    with pytest.raises(SystemExit, match="no memory file"):
        phase6.main()
