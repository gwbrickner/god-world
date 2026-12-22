"""infra/phase7_check.py and its scripted brain, on made-up messages. The check itself runs a world for minutes."""

import importlib.util
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def load(name: str):
    spec = importlib.util.spec_from_file_location(name, ROOT / f"infra/{name}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


phase7 = load("phase7_check")
brain = load("phase7_brain")


def person(id_, name, age, partner=None, parents=(), died=None) -> dict:
    one = {"id": id_, "name": name, "family": name.split(" ")[1], "age": age, "parents": list(parents)}
    one["partner"] = None if partner is None else {"villager_id": partner[0], "stage": partner[1]}
    return one | ({"died": died} if died else {})


def families(*people) -> dict:
    return {"people": list(people)}


def snapshot(*villagers) -> dict:
    return {"time_text": "Day 1, 08:00", "villagers": list(villagers)}


def villager(id_, activity="idle", job=None) -> dict:
    return {"id": id_, "place": None, "activity": activity, "needs": {}} | ({"job": job} if job else {})


JORY = person("jory", "Jory Reed", 19, parents=["ana"])
ELSIE = person("elsie", "Elsie Holt", 15, parents=["tom", "mira"])
HANNE = person("hanne", "Hanne Fenn", 79)
DIED = {"tick": 4000, "date": "Day 3", "cause": "old_age"}


def a_whole_life() -> "phase7.Tracker":
    t = phase7.Tracker()
    t.message("snapshot", 10, snapshot(villager("elsie")), 1)
    t.message("families", 10, families(JORY, ELSIE, HANNE), 1)
    t.message("families", 100, families(JORY, ELSIE | {"age": 16}, HANNE), 2)
    t.message("snapshot", 110, snapshot(villager("elsie", job="Gatherer")), 3)
    t.message("families", 200, families(JORY | {"partner": {"villager_id": "elsie", "stage": "courting"}}, ELSIE), 4)
    t.message("families", 300, families(JORY | {"partner": {"villager_id": "elsie", "stage": "engaged"}}, ELSIE), 5)
    t.message("families", 400, families(JORY | {"partner": {"villager_id": "elsie", "stage": "married"}}, ELSIE), 6)
    pip = person("pip", "Pip Reed", 0, parents=["jory", "elsie"])
    t.message("families", 500, families(JORY, ELSIE, pip, HANNE | {"died": DIED}), 7)
    t.message("snapshot", 600, snapshot(villager("jory", "at the funeral of Hanne Fenn")), 8)
    return t


LINES = [
    "Elsie came of age",
    "Jory asked Elsie to court, and they're a couple now",
    "Jory proposed to Elsie, and they're engaged now",
    "Jory and Elsie got married",
    "Pip Reed was born to Jory and Elsie",
    "Hanne Fenn died of old age at 80",
    "The village buried Hanne Fenn",
]


def told(t: "phase7.Tracker", lines=LINES) -> None:
    t.news_input = list(lines)
    t.message("news", 2000, {"entries": [{"tick": 1439, "text": " ".join(lines), "date": "Day 1"}]})
    kept = [("wedding", "Jory and Elsie got married"), ("birth", "Pip Reed was born to Jory and Elsie")]
    kept.append(("death", "Hanne Fenn died of old age at 80"))
    entries = [{"tick": 1, "kind": kind, "text": text, "villager_ids": []} for kind, text in kept]
    t.message("history", 2000, {"entries": entries})


def test_it_sees_every_step_of_a_life():
    t = a_whole_life()
    assert t.is_done()
    assert {what: e.names for what, e in t.events.items()} == {
        "came of age": ["Elsie"],
        "got a job": ["Elsie"],
        "courtship": ["Jory", "Elsie"],
        "engagement": ["Jory", "Elsie"],
        "wedding": ["Jory", "Elsie"],
        "birth": ["Pip"],
        "died of old age": ["Hanne"],
        "funeral": ["Hanne"],
    }
    assert t.events["got a job"].detail == "Gatherer" and t.events["died of old age"].tick == 4000


def test_it_passes_when_everything_was_told_and_kept():
    t = a_whole_life()
    told(t)
    assert all(ok for _, ok, _ in t.results())
    assert "All parts passed" in phase7.report(t, 3 * phase7.DAY, 60, [])


def test_what_was_left_out_of_the_news_fails():
    t = a_whole_life()
    told(t, [line for line in LINES if "buried" not in line])
    failed = [name for name, ok, _ in t.results() if not ok]
    assert failed == ["funeral"]
    assert "Some parts failed" in phase7.report(t, phase7.DAY, 60, [])


def test_a_wedding_must_be_in_the_history():
    t = a_whole_life()
    told(t)
    t.history = [e for e in t.history if e["kind"] != "wedding"]
    row = next(r for r in t.results() if r[0] == "wedding")
    assert not row[1] and "**not in the history**" in row[2]


def test_what_never_happened_fails():
    t = phase7.Tracker()
    t.message("families", 10, families(JORY, ELSIE), 1)
    assert not t.is_done()
    assert all(detail == "never happened" for _, ok, detail in t.results() if not ok)


def test_who_was_there_at_the_start_is_not_a_birth():
    t = phase7.Tracker()
    t.message("families", 10, families(JORY, ELSIE), 1)
    t.message("families", 20, families(JORY, ELSIE, person("lise", "Lise Fenn", 35)), 2)
    assert "birth" not in t.events


def test_errors_from_the_world_and_its_log_fail():
    t = a_whole_life()
    told(t)
    t.message("error", 50, {"error": "bad set_speed"})
    text = phase7.report(t, phase7.DAY, 60, ["SCRIPT ERROR: oops"])
    assert "Some parts failed" in text and "bad set_speed" in text and "SCRIPT ERROR" in text
    assert phase7.world_problems("world: fine\nERROR: autosave failed\nSCRIPT ERROR: x\n") == [
        "ERROR: autosave failed",
        "SCRIPT ERROR: x",
    ]


def test_the_news_input_comes_from_the_thought_log(tmp_path):
    log = tmp_path / "thoughts.jsonl"
    entries = [{"request": {"news": {"date_text": "Day 2", "lines": ["A", "B"]}}}, {"request": {"kind": "plan"}}]
    log.write_text("".join(json.dumps(e) + "\n" for e in entries))
    assert phase7.news_input(log) == ["A", "B"]
    assert phase7.news_input(tmp_path / "none.jsonl") == []


def test_the_world_gets_its_own_content_with_the_chosen_ages(tmp_path):
    root = phase7.make_root(tmp_path)
    assert (root / "sim/project.godot").is_file() and not (root / "sim").is_symlink()
    assert (root / "schemas/messages").is_dir()
    for villager_id, age in phase7.STARTING_AGES.items():
        assert json.loads((root / f"content/villagers/{villager_id}.json").read_text())["age"] == age
    assert json.loads((ROOT / "content/villagers/elsie.json").read_text())["age"] != 15
    assert not json.loads((root / "content/config/world.json").read_text())["talks"]["on"]


def test_the_scripted_news_tells_life_first_and_fits():
    prompt = "Rules\n- Use first names.\n\n## What happened on Day 2, oldest first\n\n- Tom chopped wood\n" + "".join(
        f"- {line}\n" for line in LINES
    )
    news = brain.news_of(prompt)
    assert len(news) <= brain.MAX_NEWS
    assert news.startswith("Elsie came of age.") and "Tom chopped wood" not in news and "Use first" not in news
    assert brain.news_of("## What happened on Day 2\n\n") == "A quiet day."


def test_the_script_says_yes_to_courting():
    options = [{"type": "null"}]
    for choice in ("decline", "accept", "end"):
        props = {"choice": {"const": choice}, "villager_id": {"const": "jory"}}
        options.append({"type": "object", "required": list(props), "properties": props})
    assert brain.courtship_of({"anyOf": options}) == {"choice": "accept", "villager_id": "jory"}
    assert brain.courtship_of({"anyOf": [{"type": "null"}]}) is None


def test_drops_are_counted_between_two_stats():
    assert phase7.dropped({"meeting": 2}, {"meeting": 5, "morning_plan": 1}) == {"meeting": 3, "morning_plan": 1}
    assert phase7.dropped({"meeting": 2}, {"meeting": 2}) == {}
    assert phase7.dropped({"meeting": 4}, {"meeting": 1}) is None, "the brain started again"


def thought(at, kind, seconds, failure=None, command=False) -> dict:
    request = {"command_id": "c-1"} if command else {"trigger": {"kind": kind}}
    entry = {"at": at, "request": request, "seconds": seconds, "failure": failure}
    return entry | ({"kind": "command"} if command else {})


def test_seconds_per_thought_by_kind_since_the_start(tmp_path):
    log = tmp_path / "thoughts.jsonl"
    entries = [
        thought("2026-12-22T01:00:00.000+00:00", "meeting", 99),  # before the run
        thought("2026-12-22T02:00:00.000+00:00", "meeting", 20),
        thought("2026-12-22T02:01:00.000+00:00", "meeting", 30, failure="timed out"),
        thought("2026-12-22T02:02:00.000+00:00", "", 40, command=True),
    ]
    log.write_text("".join(json.dumps(e) + "\n" for e in entries[:2]))
    (tmp_path / "thoughts.jsonl.1").write_text("".join(json.dumps(e) + "\n" for e in entries[2:]))
    seconds, failed = phase7.thought_seconds(log, "2026-12-22T01:30:00.000+00:00")
    assert seconds == {"meeting": [20, 30], "command": [40]} and failed == 1
    text = phase7.seconds_text(seconds)
    assert text.startswith("all 3× median 30.0 s, longest 40.0 s") and "meeting 2× median 25.0 s" in text
    assert phase7.seconds_text({}) == "no thoughts"


def test_staging_fails_on_a_dropped_plan_or_an_error_but_not_on_a_dropped_talk():
    t = phase7.Tracker()
    good = phase7.staging_rows(t, {"meeting": 4}, {"meeting": [20.0]}, 0, [])
    assert all(ok for _, ok, _ in good)
    plan = phase7.staging_rows(t, {"morning_plan": 1, "meeting": 4}, {"meeting": [20.0]}, 0, [])
    assert [name for name, ok, _ in plan if not ok] == ["no command or plan dropped"]
    restarted = phase7.staging_rows(t, None, {"meeting": [20.0]}, 0, ["ERROR: boom"])
    assert [name for name, ok, _ in restarted if not ok] == ["no errors", "no command or plan dropped"]


def test_it_watches_a_stand_in_world_for_the_days_and_comes_back_after_a_restart():
    import argparse
    import asyncio

    import websockets

    connections = []

    async def world(ws):
        hello = json.loads(await ws.recv())
        connections.append(hello["body"])
        start = 1000 if len(connections) == 1 else 1000 + phase7.DAY
        for tick, kind, body in [
            (start, "snapshot", snapshot(villager("elsie"))),
            (start, "families", families(JORY, ELSIE)),
            (
                start + 10,
                "families",
                families(JORY | {"partner": {"villager_id": "elsie", "stage": "courting"}}, ELSIE),
            ),
            (start + phase7.DAY, "snapshot", snapshot(villager("elsie"))),
        ]:
            await ws.send(json.dumps({"v": 1, "type": kind, "id": "m", "tick": tick, "body": body}))
        if len(connections) == 1:
            await ws.close()  # the world restarts
        else:
            await asyncio.sleep(1)

    async def scenario():
        async with websockets.serve(world, "127.0.0.1", 0) as server:
            port = server.sockets[0].getsockname()[1]
            args = argparse.Namespace(client=f"ws://127.0.0.1:{port}", days=2, retry_seconds=0.05)
            tracker = phase7.Tracker()
            await phase7.watch_staging(args, tracker, 0)
            return tracker

    tracker = asyncio.run(asyncio.wait_for(scenario(), 10))
    assert len(connections) == 2 and connections[0]["client_version"] == "phase7-check"
    assert tracker.tick == 1000 + 2 * phase7.DAY and tracker.events["courtship"].names == ["Jory", "Elsie"]


def test_the_script_fits_the_brains_own_answers():
    from godworld_brain import thoughts

    example = json.loads((ROOT / "tests/contracts/examples/thought_request.json").read_text())["body"]
    llm = brain.scripted()
    for _ in range(5):  # whichever action it picks
        talk = thoughts.answer_schema(example | {"trigger": {"kind": "meeting"}})
        assert llm._script([{"role": "user", "content": "?"}], talk)["tone"] == "warm"
        offer = {"ask": [{"id": "jory", "name": "Jory Reed", "step": "court"}]}
        plan = thoughts.answer_schema(example | {"trigger": {"kind": "morning_plan"}, "courtship": offer})
        assert llm._script([{"role": "user", "content": "?"}], plan)["courtship"] == {
            "choice": "court",
            "villager_id": "jory",
        }
