"""What the inspector hears about a villager's mind."""

import asyncio
import json
import sqlite3
from pathlib import Path

from fastapi.testclient import TestClient
from godworld_brain import messages
from godworld_brain.app import create_app
from godworld_brain.config import Config
from godworld_brain.fake_llm import FakeLLM
from godworld_brain.llm import LLM, MAX_TOKENS
from godworld_brain.memory import TABLES, MemoryStore
from godworld_brain.minds import describe_mind

EXAMPLES = Path(__file__).resolve().parents[1] / "contracts/examples"
HELLO, THOUGHT, EVENT, ASK = (
    json.loads((EXAMPLES / f"{name}.json").read_text())
    for name in ("hello", "thought_request", "memory_event", "mind_request")
)
W = HELLO["body"]["world_id"]
IDLE = {"action": "idle", "target": None, "reason": "Rain again."}


def ask(villager_id: str, **more) -> dict:
    return ASK | {"body": {"request_id": "mind-1", "villager_id": villager_id} | more}


def reply(sim) -> dict:
    message = sim.receive_json()
    messages.check(message, messages.FROM_BRAIN)
    assert message["type"] == "mind_reply"
    return message["body"]


def event(name: str, tick: int, who: str = "v-mira") -> dict:
    body = {
        "event_id": name.replace(" ", "-"),
        "villager_ids": [who],
        "kind": "saw",
        "text": f"Saw {name}",
        "importance": 0.6,
    }
    return EVENT | {"tick": tick, "body": body}


def think(sim, kind: str, tick: int) -> None:
    sim.send_json(THOUGHT | {"tick": tick, "body": THOUGHT["body"] | {"trigger": {"kind": kind}}})
    assert sim.receive_json()["body"]["status"] == "ok"


def test_the_whole_mind():
    start = HELLO["tick"]
    llm = FakeLLM([IDLE, IDLE | {"reason": "Bedtime.", "reflection": "A good day."}])
    with TestClient(create_app(Config(), llm)) as client, client.websocket_connect("/v1/sim") as sim:
        sim.send_json(HELLO)
        for i in range(7):
            sim.send_json(event(f"gull {i}", start + i))
        sim.send_json(event("a fox", start + 7, "tom"))
        think(sim, "morning_plan", start + 8)
        sim.send_json(ask("v-mira", max_memories=2))
        first = reply(sim)
        assert first == {
            "re": "mind-1",
            "villager_id": "v-mira",
            "thought": "Rain again.",
            "memories": [{"tick": start + 6, "text": "Saw gull 6"}, {"tick": start + 5, "text": "Saw gull 5"}],
        }
        think(sim, "evening_reflection", start + 9)
        sim.send_json(ask("v-mira"))
        later = reply(sim)
        assert later["thought"] == "Bedtime."
        assert later["reflection"] == {"tick": start + 9, "text": "A good day."}
        assert len(later["memories"]) == 5, "without max_memories"


def test_an_unknown_villager_has_an_empty_mind():
    with TestClient(create_app(Config(), FakeLLM([]))) as client, client.websocket_connect("/v1/sim") as sim:
        sim.send_json(HELLO)
        sim.send_json(ask("nobody"))
        assert reply(sim) == {"re": "mind-1", "villager_id": "nobody", "memories": []}


def test_it_does_not_wait_for_the_model():
    class Stuck(LLM):
        async def ask(self, messages, schema, max_tokens=MAX_TOKENS, can_wait=False):
            await asyncio.Event().wait()

    with TestClient(create_app(Config(), Stuck())) as client, client.websocket_connect("/v1/sim") as sim:
        sim.send_json(HELLO)
        for _ in range(3):
            sim.send_json(THOUGHT)
        sim.send_json(ask("v-mira"))
        assert reply(sim)["re"] == "mind-1"


def test_the_latest_thought_follows_the_world_back(tmp_path):
    store = MemoryStore(tmp_path / "memory.sqlite")
    store.keep_thought(W, "mira", "Old", 5)
    store.keep_thought(W, "mira", "New", 9)
    assert store.last_thought(W, "mira") == "New"
    assert store.last_thought("island-2", "mira") is None
    store.roll_back(W, 9)
    assert store.last_thought(W, "mira") == "New"
    store.roll_back(W, 8)
    assert store.last_thought(W, "mira") is None
    store.close()


def test_a_memory_file_from_before_thoughts_still_opens(tmp_path):
    path = tmp_path / "memory.sqlite"
    db = sqlite3.connect(path)
    db.executescript(f"{TABLES} PRAGMA user_version = 1;")
    db.execute("INSERT INTO reflections VALUES (?, 'mira', 3, 'A good day.')", (W,))
    db.commit()
    db.close()
    for _ in range(2):  # the second time it's already up to date
        store = MemoryStore(path)
        assert store.last_reflection(W, "mira") == (3, "A good day.")
        store.keep_thought(W, "mira", "Hm", 4)
        assert store.last_thought(W, "mira") == "Hm"
        store.close()


def test_a_broken_disk_gives_an_empty_mind(tmp_path):
    store = MemoryStore(tmp_path / "memory.sqlite")
    store.close()
    empty = {"re": "a", "villager_id": "mira", "memories": []}
    assert describe_mind(store, W, {"request_id": "a", "villager_id": "mira"}) == empty
