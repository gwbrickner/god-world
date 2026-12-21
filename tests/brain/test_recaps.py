"""While you were away: the prompt, the answer, and which reflections go in."""

import asyncio
import json
from pathlib import Path

from fastapi.testclient import TestClient
from godworld_brain import messages
from godworld_brain.app import create_app
from godworld_brain.config import Config
from godworld_brain.fake_llm import FakeLLM
from godworld_brain.llm import Failure
from godworld_brain.memory import MemoryStore
from godworld_brain.minds import MAX_REFLECTIONS, StoredMinds
from godworld_brain.recaps import think
from godworld_brain.thought_queue import ThoughtQueue

EXAMPLES = Path(__file__).resolve().parents[1] / "contracts/examples"
HELLO, REQUEST, THOUGHT = (
    json.loads((EXAMPLES / f"{name}.json").read_text())
    for name in ("hello", "thought_request_recap", "thought_request")
)
W = HELLO["body"]["world_id"]
RECAP = {"recap": "The storehouse went up."}


def request(**recap) -> dict:
    return REQUEST["body"] | {"recap": REQUEST["body"]["recap"] | {"names": {"ana": "Ana Reed"}} | recap}


def answer_to(reply: dict | Failure) -> dict:
    response = asyncio.run(think(request(), FakeLLM([reply])))
    messages.check(
        {"v": 1, "type": "action_response", "id": "brain-1", "tick": 0, "body": response}, messages.FROM_BRAIN
    )
    return response


def prompt_for(body: dict, store: MemoryStore) -> str:
    llm = FakeLLM([RECAP])
    asyncio.run(think(body, llm, minds=StoredMinds(store, W, 9000, lambda: False)))
    return llm.asked[0].messages[0]["content"]


def test_the_answer_is_nobodys_thought():
    assert answer_to({"recap": " The storehouse\nwent up. "}) == {
        "re": REQUEST["body"]["request_id"],
        "status": "ok",
        "recap": "The storehouse went up.",
    }


def test_a_bad_answer_fails():
    for reply in (Failure("no model"), {"recap": "  "}, {"recap": "x" * 601}, {}):
        response = answer_to(reply)
        assert response["status"] == "failed"
        assert "villager_id" not in response


def test_the_prompt_has_what_happened_and_who_thought_what(tmp_path):
    store = MemoryStore(tmp_path / "memory.sqlite")
    store.add_reflection(W, "ana", "Before you left.", 6000)
    store.add_reflection(W, "ana", "The storehouse helps.", 7000)
    store.add_reflection(W, "gone", "Nobody knows me.", 7001)
    store.add_reflection("another world", "ana", "Elsewhere.", 7002)
    prompt = prompt_for(request(since_tick=6000, lines=["Ana and Tom talked: the rain"]), store)
    assert "- Ana and Tom talked: the rain\n" in prompt
    assert "- Ana Reed: The storehouse helps.\n" in prompt
    for left_out in ("Before you left", "Nobody knows me", "Elsewhere", "nothing that anyone noted"):
        assert left_out not in prompt


def test_only_the_newest_reflections_oldest_first(tmp_path):
    store = MemoryStore(tmp_path / "memory.sqlite")
    count = MAX_REFLECTIONS + 3
    for i in range(count):
        store.add_reflection(W, "ana", f"day {i:02}", 7000 + i)
    found = store.reflections_since(W, 0, ["ana"], MAX_REFLECTIONS)
    assert found == [("ana", f"day {i:02}") for i in range(3, count)]


def test_a_quiet_time_has_a_prompt_too(tmp_path):
    prompt = prompt_for(request(lines=[]), MemoryStore(tmp_path / "memory.sqlite"))
    assert prompt.count("- nothing that anyone noted") == 2


def test_it_comes_before_villagers_thoughts():
    async def order() -> list[str]:
        answered = []

        async def respond(response: dict) -> None:
            answered.append(response["re"])

        idle = {"action": "idle", "target": None, "reason": "Rain again."}
        queue = ThoughtQueue(FakeLLM([RECAP, idle]), respond)
        await queue.add(THOUGHT["body"] | {"request_id": "plan", "trigger": {"kind": "morning_plan"}})
        await queue.add(request() | {"request_id": "recap"})
        running = asyncio.create_task(queue.run())
        while len(answered) < 2:
            await asyncio.sleep(0)
        running.cancel()
        return answered

    assert asyncio.run(order()) == ["recap", "plan"]


def test_the_whole_way_and_into_the_log():
    config = Config()
    llm = FakeLLM([RECAP])
    with TestClient(create_app(config, llm)) as client, client.websocket_connect("/v1/sim") as sim:
        sim.send_json(HELLO)
        sim.send_json(REQUEST)
        message = sim.receive_json()
        messages.check(message, messages.FROM_BRAIN)
        assert message["body"]["recap"] == RECAP["recap"]
    entry = json.loads(config.thought_log.read_text().splitlines()[-1])
    assert (entry["request"], entry["answer"]) == (REQUEST["body"], RECAP)
