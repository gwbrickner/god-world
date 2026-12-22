"""The daily news: the prompt, the answer, and its place in the queue."""

import asyncio
import json
from pathlib import Path

import pytest
from godworld_brain import messages
from godworld_brain.fake_llm import FakeLLM
from godworld_brain.llm import Failure
from godworld_brain.news import build_prompt, headline, think, what_is_made_up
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
    assert answer_to({"news": " Wren and Col\ngot married. "}) == {
        "re": REQUEST["request_id"],
        "status": "ok",
        "news": "Wren and Col got married.",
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


BOAT = ["The Holts started a field", "A boat brought Arlo Penn, who came to stay"]
QUIET = ["Ana and Lise talked: Ana told Lise about her worry from the fishing spot"]
BUSY = ["The Holts started a field", "Jory Reed and Mira Holt got married", "The god said yes to the storehouse"]


@pytest.mark.parametrize(
    ("text", "lines", "made_up"),
    [
        # The first is what the real model wrote.
        ("Little Thomas has arrived! The god blessed our efforts today.", QUIET, "arrived"),
        ("Ana told Lise about her worry, and the god smiled.", QUIET, "god"),
        ("Ana told Lise what worries her, and Thomas listened.", QUIET, "Thomas"),
        ("Everyone came to the funeral.", QUIET, "funeral"),
        ("Arlo Penn has arrived by boat.", BOAT, ""),
        ("Little Arlo was born today.", BOAT, "born"),
        ("Ana told Lise what worries her at the fishing spot.", QUIET, ""),
        ("Jory and Mira are wed! The Holts started a field.", BUSY, ""),
        ("Jory and Mira are married, and the god wants a storehouse.", BUSY, ""),
        ("Jory and Mira are married, and the god blessed them.", BUSY, "blessed"),
    ],
)
def test_the_news_has_only_what_the_lines_say(text, lines, made_up):
    assert what_is_made_up(text, lines) == made_up


def test_made_up_news_is_replaced_by_the_days_headline():
    request = REQUEST | {"news": {"date_text": "winter day 6, year 2", "lines": QUIET}}
    response = asyncio.run(think(request, FakeLLM([{"news": "Little Thomas has arrived!"}])))
    assert response["news"] == f"{QUIET[0]}."


def test_someone_new_is_the_headline_on_a_quiet_day():
    assert headline([*BOAT, "Ana told Lise what worries her"]) == BOAT[1]


def test_a_rule_says_what_matters_most_and_whether_the_god_did_anything():
    assert headline(BUSY) == "Jory Reed and Mira Holt got married"
    assert headline(QUIET) == QUIET[0]
    for lines, says in ((BUSY, 'Say "the god" for the god.'), (QUIET, "don't mention the god")):
        prompt = build_prompt(REQUEST | {"news": {"date_text": "spring day 1, year 1", "lines": lines}})
        assert f'Start with this: "{headline(lines)}"' in prompt
        assert says in prompt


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
