"""Letters from villagers to the god (#333)."""

import asyncio

from godworld_brain import letters
from godworld_brain.fake_llm import FakeLLM
from godworld_brain.llm import Failure
from godworld_brain.minds import Minds
from godworld_brain.thought_queue import AS_IMPORTANT_AS, ThoughtQueue
from test_chat import Remembers, request

WORDS = {"letter": "I didn't think Oskar would get up again.\nThen you came by."}


def asked(why="thanks", about="The god made Oskar well again") -> dict:
    asked = request()
    del asked["chat"]
    return asked | {"trigger": {"kind": "letter"}, "letter": {"why": why, "about": about}}


def think(llm, one, minds: Minds | None = None) -> dict:
    return asyncio.run(letters.think(one, llm, None, minds or Remembers()))


def test_they_write_about_the_reason_from_what_they_know():
    llm = FakeLLM([WORDS])
    answer = think(llm, asked())
    assert answer == {
        "re": "tr-1",
        "villager_id": "mira",
        "status": "ok",
        "letter": "I didn't think Oskar would get up again. Then you came by.",
    }
    prompt = llm.asked[0].messages[0]["content"]
    for part in ("Mira Holt, 27", "You're grateful", "The god made Oskar well again", "- memory number 1\n"):
        assert part in prompt, part
    assert "$" not in prompt


def test_every_reason_the_contract_knows_has_words():
    for why in ("thanks", "big", "worry", "hurt"):
        llm = FakeLLM([WORDS])
        assert think(llm, asked(why))["status"] == "ok"


def test_no_words_is_a_failure():
    assert think(FakeLLM([Failure("too slow")]), asked())["status"] == "failed"
    assert think(FakeLLM([{"letter": " \n"}]), asked())["status"] == "failed"


def test_it_waits_in_line_like_an_evening_thought():
    assert AS_IMPORTANT_AS["letter"] == "evening_reflection"
    answered = []

    async def run():
        async def respond(response):
            answered.append(response)

        queue = ThoughtQueue(FakeLLM([WORDS]), respond, quiet_seconds=1.0)
        thinking = asyncio.create_task(queue.run())
        await queue.add(asked())
        while not answered:
            await asyncio.sleep(0.001)
        thinking.cancel()

    asyncio.run(run())
    assert "letter" in answered[0]
