"""What villagers remember, on its own and over the sim's socket."""

import asyncio
import json
import sqlite3
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from godworld_brain.app import create_app
from godworld_brain.config import Config
from godworld_brain.fake_llm import FakeLLM
from godworld_brain.memory import Memory, MemoryRules, MemoryStore
from godworld_brain.minds import Minds, StoredMinds
from godworld_brain.thoughts import think

EXAMPLES = Path(__file__).resolve().parents[1] / "contracts/examples"
HELLO = json.loads((EXAMPLES / "hello.json").read_text())
EVENT = json.loads((EXAMPLES / "memory_event.json").read_text())
W = "island-1"


@pytest.fixture
def store(tmp_path):
    store = MemoryStore(tmp_path / "new/folder/memory.sqlite")
    yield store
    store.close()


def event(name: str, importance: float = 0.6, text: str = "", who: tuple = ("mira",)) -> dict:
    text = text or f"Something about {name}"
    return {"event_id": name, "villager_ids": list(who), "kind": "saw", "text": text, "importance": importance}


def toms_memories(config: Config) -> list[str]:
    """Reads the file itself: the app's own store belongs to the app's thread."""
    store = MemoryStore(config.memory_db)
    try:
        return names(store.newest(W, "tom", 10))
    finally:
        store.close()


def names(memories: list[Memory]) -> list[str]:
    return [m.event_id for m in memories]


def test_everyone_involved_remembers_it_once(store):
    for _ in range(2):
        store.add_event(W, EVENT["body"], 2890)
    memory = Memory("ev-000041", 2890, "talk", "Mira and Tom talked at the well", 0.3, ("well",))
    assert store.newest(W, "mira", 10) == [memory]
    assert store.newest(W, "tom", 10) == [memory]
    assert store.newest(W, "ana", 10) == []


def test_memories_survive_a_restart(tmp_path):
    path = tmp_path / "memory.sqlite"
    for tick in (1, 2):
        store = MemoryStore(path)
        store.add_event(W, event(f"e{tick}"), tick)
        store.close()
    store = MemoryStore(path)
    assert names(store.newest(W, "mira", 10)) == ["e2", "e1"]
    store.close()


def test_a_newer_memory_file_is_refused(tmp_path):
    path = tmp_path / "memory.sqlite"
    db = sqlite3.connect(path)
    db.execute("PRAGMA user_version = 99")
    db.close()
    with pytest.raises(RuntimeError, match="version 99"):
        MemoryStore(path)


def test_rolling_back_forgets_the_future(store):
    for tick in (10, 20, 30):
        store.add_event(W, event(f"e{tick}") | {"related_ids": ["well"]}, tick)
        store.add_reflection(W, "mira", f"day {tick}", tick)
    assert store.roll_back(W, 20) == 2
    assert names(store.newest(W, "mira", 10)) == ["e20", "e10"]
    assert store.last_reflection(W, "mira") == (20, "day 20")
    store.add_event(W, event("e30", text="It went differently"), 25)
    again = store.newest(W, "mira", 1)[0]
    assert (again.text, again.related_ids) == ("It went differently", ())


def test_each_world_has_its_own_memories(store):
    store.add_event(W, event("a"), 500)
    store.add_reflection(W, "mira", "a day", 500)
    store.add_event("island-2", event("a", text="Elsewhere"), 3)
    assert store.roll_back("island-2", 0) == 1
    assert names(store.newest(W, "mira", 10)) == ["a"]
    assert store.last_reflection(W, "mira")[1] == "a day"
    assert store.last_reflection("island-2", "mira") is None


def test_unimportant_memories_fade_with_game_time(tmp_path):
    store = MemoryStore(tmp_path / "m.sqlite", MemoryRules(fades_below=0.5, fades_after_ticks=100))
    store.add_event(W, event("small", 0.49), 1)
    store.add_event(W, event("big", 0.5), 1)
    store.add_event("island-2", event("small", 0.1), 1)
    store.add_event(W, event("later", 0.1, who=("tom",)), 101)
    assert names(store.newest(W, "mira", 10)) == ["big", "small"], "exactly 100 ticks old"
    store.add_event(W, event("last", 0.1, who=("tom",)), 102)
    assert names(store.newest(W, "mira", 10)) == ["big"]
    assert names(store.newest(W, "tom", 10)) == ["last", "later"]
    assert names(store.newest("island-2", "mira", 10)) == ["small"], "no time has passed there"
    store.close()


def test_a_prompt_gets_the_newest_and_the_most_important(tmp_path):
    store = MemoryStore(tmp_path / "m.sqlite", MemoryRules(newest=2, most_important=2))
    importances = {"wedding": 0.9, "rain": 0.1, "storm": 0.8, "walk": 0.2, "feast": 0.8, "god": 1.0, "nap": 0.1}
    for tick, (name, importance) in enumerate(importances.items()):
        store.add_event(W, event(name, importance), tick)
    assert names(store.for_prompt(W, "mira")) == ["nap", "god", "feast", "wedding"]
    assert store.for_prompt(W, "tom") == []
    deep = store.for_prompt(W, "mira", MemoryRules(newest=1, most_important=1), factor=2)
    assert names(deep) == ["nap", "god", "feast", "wedding"], "a deep thought gets twice as many"
    store.close()


def test_memories_that_would_not_fit_are_left_out(tmp_path):
    rules = MemoryRules(newest=3, most_important=1, max_characters=100)
    store = MemoryStore(tmp_path / "m.sqlite", rules)
    store.add_event(W, event("important", 0.9, "i" * 50), 1)
    store.add_event(W, event("short", 0.1, "s" * 20), 2)
    store.add_event(W, event("long", 0.1, "l" * 40), 3)
    store.add_event(W, event("new", 0.1, "n" * 30), 4)
    assert names(store.for_prompt(W, "mira")) == ["new", "short", "important"]
    store.close()


def test_over_the_socket():
    app = create_app(Config(), FakeLLM([]))
    with TestClient(app) as client:

        def connect(tick: int, *events: dict) -> list[str]:
            with client.websocket_connect("/v1/sim") as sim:
                sim.send_json(HELLO | {"tick": tick})
                for e in events:
                    sim.send_json(e)
                sim.send_json({"v": 2})  # refused, so everything before it has been handled
                assert sim.receive()["code"] == 1008
            return toms_memories(app.state.config)

        later = EVENT | {"tick": 2900, "body": EVENT["body"] | {"event_id": "ev-000042"}}
        assert connect(2880, EVENT, later) == ["ev-000042", "ev-000041"]
        assert connect(2900) == ["ev-000042", "ev-000041"]
        assert connect(2899) == ["ev-000041"]
        assert connect(2880) == []


def test_a_talk_is_thought_about_with_what_both_remember(tmp_path):
    request = json.loads((EXAMPLES / "thought_request.json").read_text())
    tom = {"id": "tom", "name": "Tom Holt", "traits": {}, "relationship": 0.5}
    menu = [{"id": "talk_to", "hint": "Talk.", "targets": [{"id": "tom", "label": "Tom Holt"}]}]
    request["body"] |= {"trigger": {"kind": "meeting"}, "others": [tom], "menu": menu}
    talk = {"action": "talk_to", "target": "tom", "reason": "Hi", "summary": "They made up", "tone": "warm"}
    config = Config(thought_log=tmp_path / "log.jsonl")

    def talk_with(llm: FakeLLM) -> None:
        with TestClient(create_app(config, llm)) as client, client.websocket_connect("/v1/sim") as sim:
            sim.send_json(HELLO)
            for i, who in enumerate(["v-mira", "tom", "ana"]):
                body = event(f"ev-{i}", text=f"{who} saw a gull", who=(who,))
                sim.send_json(EVENT | {"tick": HELLO["tick"], "body": body})
            sim.send_json(request)
            assert sim.receive_json()["body"]["summary"] == "They made up"

    llm = FakeLLM([talk])
    talk_with(llm)
    prompt = llm.asked[0].messages[0]["content"]
    assert "- v-mira saw a gull" in prompt and "- tom saw a gull" in prompt
    assert "ana saw a gull" not in prompt
    entry = json.loads(config.thought_log.read_text())
    assert entry["memories"] == {"v-mira": ["v-mira saw a gull"], "tom": ["tom saw a gull"]}

    class Recorded(Minds):
        def memories(self, villager_id, kind, factor=1):
            return entry["memories"][villager_id]

    assert asyncio.run(think(entry["request"], FakeLLM.from_log(config.thought_log), minds=Recorded()))


def evening(name: str, tick: int) -> dict:
    request = json.loads((EXAMPLES / "thought_request.json").read_text())
    request["body"] |= {"request_id": name, "trigger": {"kind": "evening_reflection"}}
    return request | {"tick": tick}


def test_the_last_day_is_told_in_order(store):
    for tick, name in [(10, "yesterday"), (1500, "breakfast"), (2000, "lunch"), (2100, "dinner")]:
        store.add_event(W, event(name), tick)
    assert names(store.last_day(W, "mira", 2200)) == ["breakfast", "lunch", "dinner"]


def test_a_long_day_keeps_what_matters_most(store):
    for i in range(30):
        store.add_event(W, event(f"e{i}", importance=0.9 if i in (3, 7) else 0.5), 100 + i)
    day = names(store.last_day(W, "mira", 200))
    assert day == ["e3", "e7", *[f"e{i}" for i in range(12, 30)]]
    for i in range(10):
        store.add_event(W, event(f"long{i}", importance=1.0, text="x" * 160), 140 + i)
    assert sum(len(m.text) for m in store.last_day(W, "mira", 200)) <= 1200


def test_reflections_over_the_socket():
    """Kept in the brain, in the next prompt, and forgotten when the world goes back."""
    idle = {"action": "idle", "target": None, "reason": "Time for bed"}
    config = Config()
    llm = FakeLLM([idle | {"reflection": "A good day."}, idle | {"reflection": "Another."}, idle])
    with TestClient(create_app(config, llm)) as client:
        with client.websocket_connect("/v1/sim") as sim:
            sim.send_json(HELLO)
            for i, name in enumerate(["one", "two"]):
                sim.send_json(evening(name, HELLO["tick"] + 10 + i))
                assert sim.receive_json()["body"] == {"re": name, "villager_id": "v-mira", "status": "ok"} | idle
        with client.websocket_connect("/v1/sim") as sim:
            sim.send_json(HELLO | {"tick": HELLO["tick"] + 10})
            morning = json.loads((EXAMPLES / "thought_request.json").read_text())
            sim.send_json(morning)
            assert sim.receive_json()["body"]["status"] == "ok"
    prompts = [asked.messages[0]["content"] for asked in llm.asked]
    assert "earlier day" not in prompts[0]
    assert "earlier day\n\nA good day.\n" in prompts[1]
    assert "earlier day\n\nA good day.\n" in prompts[2], "the second one hasn't happened any more"


def test_a_sim_that_left_gets_no_reflection(store):
    minds = [StoredMinds(store, W, 5, lambda is_over=is_over: is_over) for is_over in (True, False)]
    minds[0].keep_reflection("mira", "Too late")
    assert store.last_reflection(W, "mira") is None
    minds[1].keep_reflection("mira", "In time")
    assert store.last_reflection(W, "mira") == (5, "In time")


def test_a_broken_disk_only_costs_the_memories(store):
    store.close()
    minds = StoredMinds(store, W, 5, lambda: False)
    assert (minds.memories("mira", "meeting"), minds.reflection("mira")) == ([], None)
    minds.keep_reflection("mira", "Lost")


def test_an_event_that_breaks_the_contract_is_not_stored():
    app = create_app(Config(), FakeLLM([]))
    with TestClient(app) as client, client.websocket_connect("/v1/sim") as sim:
        sim.send_json(HELLO)
        sim.send_json(EVENT | {"body": EVENT["body"] | {"importance": 2}})
        assert sim.receive()["code"] == 1008
        assert toms_memories(app.state.config) == []


def test_a_full_disk_does_not_end_the_connection(monkeypatch):
    app = create_app(Config(), FakeLLM([]))
    with TestClient(app) as client:

        def fail(*_):
            raise sqlite3.OperationalError("database or disk is full")

        monkeypatch.setattr(app.state.memories, "add_event", fail)
        with client.websocket_connect("/v1/sim") as sim:
            sim.send_json(HELLO)
            sim.send_json(EVENT)
            sim.send_json(EVENT | {"id": "sim-000901"})
            sim.send_json({"v": 2})
            assert "v" in sim.receive()["reason"]
