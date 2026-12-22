"""What two villagers have to talk about (#354)."""

import asyncio
import json
from pathlib import Path

import pytest
from godworld_brain import talks
from godworld_brain.fake_llm import FakeLLM
from godworld_brain.memory import DAY, MemoryStore
from godworld_brain.minds import StoredMinds
from godworld_brain.thoughts import build_prompt, think

EXAMPLES = Path(__file__).resolve().parents[1] / "contracts/examples"
W = "w-1"
NOW = 10 * DAY


@pytest.fixture
def store(tmp_path):
    store = MemoryStore(tmp_path / "memory.sqlite")
    yield store
    store.close()


def remember(store, who, event_id, text, tick=NOW - 60, kind="did", importance=0.2):
    event = {"villager_ids": who, "event_id": event_id, "kind": kind, "text": text, "importance": importance}
    store.add_event(W, event, tick)


def minds(store, tick=NOW):
    return StoredMinds(store, W, tick, lambda: False)


def told(store, one="tom", other="ana"):
    return [memory.text for memory in minds(store).to_tell(one, other)]


def meeting(social=45.0) -> dict:
    """Tom and Ana talk."""
    needs = {"hunger": 80, "rest": 40, "social": social}
    base = json.loads((EXAMPLES / "thought_request.json").read_text())["body"]
    tom = base["villager"] | {"id": "tom", "name": "Tom Holt", "needs": needs}
    ana = {"id": "ana", "name": "Ana Reed", "traits": {"kind": 0.5}, "relationship": 0.0, "needs": needs}
    menu = [{"id": "talk_to", "hint": "Find someone.", "targets": [{"id": "ana", "label": "Ana Reed"}]}]
    return base | {"trigger": {"kind": "meeting"}, "villager": tom, "others": [ana], "menu": menu}


def test_what_they_did_themselves_comes_before_hearsay(store):
    remember(store, ["tom"], "e1", "Tom gathered at the forest")
    remember(store, ["tom", "elsie"], "e2", "Elsie and Tom talked: Lise looked lonely", NOW - 5, "talk", 0.4)
    assert told(store) == ["Tom gathered at the forest", "Elsie and Tom talked: Lise looked lonely"]


def test_nobody_is_told_the_same_thing_twice_but_others_are(store):
    remember(store, ["tom"], "e1", "Tom saw a fox")
    minds(store).keep_told("tom", "ana", minds(store).to_tell("tom", "ana"))
    assert told(store) == []
    assert told(store, other="mira") == ["Tom saw a fox"], "news still spreads"
    remember(store, ["tom"], "e2", "Tom found a berry bush")
    assert told(store, other="mira") == ["Tom found a berry bush", "Tom saw a fox"], "a told one counts for less"


def test_what_both_remember_is_no_news_unless_it_is_big_and_from_today(store):
    remember(store, ["tom", "ana"], "e1", "Ana and Tom talked: it rained", kind="talk", importance=0.4)
    remember(store, ["tom", "ana"], "e2", "Mira and Jory got married", kind="wedding", importance=0.9)
    remember(store, ["tom", "ana"], "e3", "Pip was born", NOW - 3 * DAY, "birth", 0.9)
    assert told(store) == ["Mira and Jory got married"]


def test_the_topic_is_from_today_or_else_small_talk(store):
    remember(store, ["ana"], "e1", "Ana finished the storehouse", NOW - 30)
    remember(store, ["tom"], "e2", "Tom chopped wood", NOW - 90)
    request = meeting()
    assert talks.topic(request, talks.to_tell(request, minds(store)), minds(store)) == (
        "this from today: Ana finished the storehouse"
    )
    later = minds(store, NOW + 5 * DAY)
    topics = {talks.topic(request | {"request_id": f"tr-{i}"}, talks.to_tell(request, later), later) for i in range(60)}
    assert len(topics) == len(talks.SMALL_TALK), "a different one each time"
    assert not any("{" in topic or "lonely" in topic for topic in topics)


def test_loneliness_is_only_mentioned_when_it_is_urgent():
    calm = build_prompt(meeting(social=45.0))
    assert "social" not in calm and "lonely" not in calm and "rest a problem" not in calm and "all fine" in calm
    assert build_prompt(meeting(social=3.0)).count("social urgent") == 2


def test_a_talk_has_its_topic_and_is_remembered_as_told(store):
    remember(store, ["tom"], "e1", "Tom saw a fox")
    answer = {"action": "talk_to", "target": "ana", "reason": "Hm.", "summary": "Tom saw a fox.", "tone": "warm"}
    llm = FakeLLM([answer, answer])
    assert asyncio.run(think(meeting(), llm, minds=minds(store)))["status"] == "ok"
    first = llm.asked[0].messages[0]["content"]
    assert "this from today: Tom saw a fox." in first and "- Tom saw a fox\n" in first
    asyncio.run(think(meeting(), llm, minds=minds(store)))
    assert "fox" not in llm.asked[1].messages[0]["content"]


def test_nobody_says_that_it_went_as_planned(store):
    remember(store, ["tom"], "e1", "Tom went to the forest, as planned")
    llm = FakeLLM([{"action": "talk_to", "target": "ana", "reason": "Hm.", "summary": "Tom left.", "tone": "warm"}])
    asyncio.run(think(meeting(), llm, minds=minds(store)))
    prompt = llm.asked[0].messages[0]["content"]
    assert "Tom went to the forest" in prompt and "as planned" not in prompt


def test_a_failed_talk_told_nobody_anything(store):
    remember(store, ["tom"], "e1", "Tom saw a fox")
    assert asyncio.run(think(meeting(), FakeLLM([{"action": "fly"}]), minds=minds(store)))["status"] == "failed"
    assert told(store) == ["Tom saw a fox"]


def test_an_older_file_gets_the_new_table(tmp_path):
    path = tmp_path / "memory.sqlite"
    old = MemoryStore(path)
    remember(old, ["tom"], "e1", "Tom saw a fox")
    old._db.executescript("DROP TABLE told; PRAGMA user_version = 2;")
    old.close()
    store = MemoryStore(path)
    assert told(store) == ["Tom saw a fox"]
    minds(store).keep_told("tom", "ana", minds(store).to_tell("tom", "ana"))
    assert told(store) == []
    store.close()


def test_the_mood_from_the_sim_decides_how_they_talk():
    request = meeting()
    request["others"][0]["relationship"] = 0.9
    ways = {talks.way_of_talking(request | {"request_id": f"tr-{i}", "mood": "tense"}) for i in range(200)}
    assert len(ways) == 2 * len(talks.UNFRIENDLY), "friends can have a bad day"
    prompt = build_prompt(request | {"mood": "tense"})
    assert "This talk went badly" in prompt and '"tone"' not in prompt
    assert '"tone"' in build_prompt(request)


def test_the_answer_has_the_mood_as_its_tone():
    answer = {"action": "talk_to", "target": "ana", "reason": "Hm.", "summary": "Tom saw a fox."}
    for given, status in ((answer, "ok"), (answer | {"tone": "warm"}, "failed")):
        response = asyncio.run(think(meeting() | {"mood": "tense"}, FakeLLM([given])))
        assert response["status"] == status
        assert response.get("tone") == ("tense" if status == "ok" else None)


def test_friends_and_rivals_bring_things_up_in_their_own_ways():
    def ways(score: float) -> set[str]:
        request = meeting()
        request["others"][0]["relationship"] = score
        return {talks.way_of_talking(request | {"request_id": f"tr-{i}"}) for i in range(200)}

    assert len(ways(0.9)) == 2 * len(talks.FRIENDLY), "either of them starts"
    assert len(ways(-0.9)) == 2 * len(talks.UNFRIENDLY)
    assert "Tom teases Ana about" in ways(0.9) and "Ana mocks Tom over" in ways(-0.9)
    assert not {"Tom teases Ana about", "Tom mocks Ana over"} & ways(0.0)
