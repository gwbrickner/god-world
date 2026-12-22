"""The daily news: the prompt, the answer, and its place in the queue."""

import asyncio
import json
from pathlib import Path

from godworld_brain import messages
from godworld_brain.fake_llm import FakeLLM
from godworld_brain.llm import Failure
from godworld_brain.news import think
from godworld_brain.thought_queue import ThoughtQueue

EXAMPLES = Path(__file__).resolve().parents[1] / "contracts/examples"
REQUEST, THOUGHT, RECAP = (
    json.loads((EXAMPLES / f"{name}.json").read_text())["body"]
    for name in ("thought_request_news", "thought_request", "thought_request_recap")
)


def answer_to(reply: dict | Failure) -> dict:
    response = asyncio.run(think(REQUEST, FakeLLM([reply])))
    messages.check(
        {"v": 1, "type": "action_response", "id": "brain-1", "tick": 0, "body": response}, messages.FROM_BRAIN
    )
    return response


def test_the_answer_is_nobodys_thought():
    assert answer_to({"news": " Mira and Tom\ngot married. "}) == {
        "re": REQUEST["request_id"],
        "status": "ok",
        "news": "Mira and Tom got married.",
    }


def test_a_bad_answer_fails():
    for reply in (Failure("no model"), {"news": "  "}, {"news": "x" * 241}, {}):
        response = answer_to(reply)
        assert response["status"] == "failed"
        assert "villager_id" not in response


def test_the_prompt_has_the_day_and_what_happened():
    llm = FakeLLM([{"news": "It rained."}])
    lines = ["Mira and Tom got married", "Ana and Jory talked: the $rain"]
    asyncio.run(think(REQUEST | {"news": {"date_text": "spring day 4, year 2", "lines": lines}}, llm))
    prompt = llm.asked[0].messages[0]["content"]
    assert "spring day 4, year 2" in prompt
    assert "- Mira and Tom got married\n- Ana and Jory talked: the $rain" in prompt


def test_it_waits_its_turn_like_a_reflection():
    answered = []

    async def respond(response: dict) -> None:
        answered.append(response["re"])

    def thought(kind: str) -> dict:
        return THOUGHT | {"request_id": kind, "trigger": {"kind": kind}}

    async def scenario() -> None:
        queue = ThoughtQueue(FakeLLM(lambda *_: Failure("never mind")), respond, 10)
        await queue.add(thought("evening_reflection"))
        await queue.add(REQUEST | {"request_id": "news"})
        await queue.add(thought("morning_plan"))
        await queue.add(RECAP | {"request_id": "recap"})
        thinking = asyncio.create_task(queue.run())
        while len(answered) < 4:
            await asyncio.sleep(0)
        thinking.cancel()

    asyncio.run(asyncio.wait_for(scenario(), 5))
    assert answered == ["recap", "morning_plan", "evening_reflection", "news"]
