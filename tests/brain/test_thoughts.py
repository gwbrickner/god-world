"""The prompt, what the model may answer, the queue and its stats."""

import asyncio
import json
import re
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from godworld_brain import content, messages
from godworld_brain.app import create_app
from godworld_brain.config import Config
from godworld_brain.fake_llm import FakeLLM
from godworld_brain.llm import LLM, MAX_TOKENS, Failure, Reply, check_answer
from godworld_brain.minds import Minds
from godworld_brain.stats import Stats
from godworld_brain.thought_queue import AS_IMPORTANT_AS, PRIORITY, ThoughtQueue
from godworld_brain.thoughts import TEMPLATE, TO_THE_GOD, answer_schema, build_prompt, think

TOM = {"id": "tom", "name": "Tom Holt", "traits": {"kind": 0.9}, "needs": {"rest": 12}, "relationship": -0.25}
TALK = {"action": "talk_to", "target": "tom", "reason": "I like Tom.", "summary": "Mira asked Tom about lunch"}

EXAMPLES = Path(__file__).resolve().parents[1] / "contracts/examples"
REQUEST = json.loads((EXAMPLES / "thought_request.json").read_text())
ORDER = {"scope": {"all": True}, "action": "go_to", "target": "well"}
IDLE = {"action": "idle", "target": None, "reason": "Rain again."}


class SomeMinds(Minds):
    def __init__(self, memories: dict, reflection: str | None = None) -> None:
        self.asked = []
        self.kept = []
        self._memories = memories
        self._reflection = reflection

    def memories(self, villager_id, kind, factor=1):
        self.asked.append((villager_id, kind))
        return self._memories[villager_id]

    def reflection(self, villager_id):
        assert villager_id == "v-mira"
        return self._reflection

    def keep_reflection(self, villager_id, text):
        self.kept.append((villager_id, text))


def any_good_answer(messages: list[dict], schema: dict) -> dict:
    prompt = messages[0]["content"]
    if '"response"' in prompt:
        return IDLE | {"response": "comply"}
    if '"reflection"' in prompt:
        return IDLE | {"reflection": "A quiet day."}
    return IDLE | ({"summary": "The rain", "tone": "neutral"} if '"summary"' in prompt else {})


def request(name: str, kind: str = "morning_plan") -> dict:
    trigger = {"kind": kind} | ({"order": ORDER} if kind == "command" else {})
    return REQUEST["body"] | {"request_id": name, "trigger": trigger}


def answer_to(body: dict, reply: dict | Failure) -> dict:
    response = asyncio.run(think(body, FakeLLM([reply])))
    envelope = {"v": 1, "type": "action_response", "id": "brain-1", "tick": 0, "body": response}
    messages.check(envelope, messages.FROM_BRAIN)
    return response


def test_a_good_answer_becomes_a_response():
    reply = {"action": "go_to", "target": "well", "reason": "I'm thirsty."}
    assert (
        answer_to(REQUEST["body"], reply)
        == {
            "re": "tr-000045",
            "villager_id": "v-mira",
            "status": "ok",
        }
        | reply
    )


@pytest.mark.parametrize(
    "change",
    [
        {"action": "fly"},
        {"action": "go_to"},
        {"action": "go_to", "target": "moon"},
        {"target": "well"},
        {"reason": "x" * 161},
        {"reason": ""},
        {"extra": 1},
        {"response": "comply"},
    ],
)
def test_anything_off_the_menu_fails(change):
    assert answer_to(REQUEST["body"], IDLE | change)["status"] == "failed"


def test_a_model_failure_says_why_on_one_short_line():
    response = answer_to(REQUEST["body"], Failure("down\n" + "x" * 300))
    assert response["status"] == "failed"
    assert response["error"].startswith("down x")


def test_commands_also_need_a_response():
    body = request("a", "command")
    assert answer_to(body, IDLE)["status"] == "failed"
    assert answer_to(body, IDLE | {"response": "refuse"})["response"] == "refuse"
    deal = {"response": "negotiate", "counter_offer": "End the drought."}
    assert answer_to(body, IDLE | deal)["status"] == "failed", "not offered yet"


def test_a_command_is_answered_before_the_reason_is_given():
    for option in answer_schema(request("a", "command"))["anyOf"]:
        assert list(option["properties"]) == ["action", "target", "response", "reason"]


@pytest.mark.parametrize(
    ("trust", "fear", "words"),
    [
        (0.8, 0.7, "Mira Holt trusts the god deeply, and Mira Holt is terrified of the god's punishment."),
        (0.6, 0.4, "Mira Holt trusts the god, and Mira Holt is afraid of the god's punishment."),
        (0.5, 0.2, "Mira Holt trusts the god a little, but has doubts, and Mira Holt isn't afraid of being punished."),
        (0.1, 0.0, "Mira Holt doesn't trust the god, and Mira Holt isn't afraid of being punished."),
    ],
)
def test_a_command_says_how_they_feel_about_the_god(trust, fear, words):
    body = request("a", "command")
    prompt = build_prompt(body | {"villager": body["villager"] | {"trust": trust, "fear": fear}})
    assert words in prompt


def test_the_prompt_holds_the_whole_request():
    prompt = build_prompt(REQUEST["body"])
    for text in [
        "Mira Holt",
        "27 (adult)",
        "curious 0.8",
        "cooking 34",
        "0.62",
        "hunger a problem",
        "autumn day 6, year 2, 07:10",
        "light rain, cold north wind",
        "Holt house",
        "waking up",
        "grain 64, flour 3, bread 0",
        "you are planning your day: A new day begins",
        "- bake_bread: Bake bread at a bakery",
        "  - target mill: the mill",
    ]:
        assert text in prompt, text
    assert '"response"' not in prompt
    command = build_prompt(request("a", "command"))
    assert "the god gave you an order (go_to, target well)" in command
    assert "comply_grudgingly or refuse" in command
    assert "negotiate" not in command
    assert "$" not in prompt + command


def test_need_words_change_where_the_sim_acts(tmp_path, monkeypatch):
    def words(act_below: int, urgent_below: int) -> str:
        folder = tmp_path / f"{act_below}-{urgent_below}"
        for name, text in [
            ("needs/hunger.json", {"id": "hunger", "act_below": act_below}),
            ("config/world.json", {"urgent_need_below": urgent_below}),
        ]:
            (folder / name).parent.mkdir(parents=True)
            (folder / name).write_text(json.dumps(text))
        monkeypatch.setattr(content, "CONTENT", folder)
        prompt = build_prompt(REQUEST["body"] | {"villager": REQUEST["body"]["villager"] | {"needs": {"hunger": 40}}})
        return prompt.split("is fine)\n\n")[1].splitlines()[0]

    assert words(40, 15) == "hunger fine", "acts below it, not at it"
    assert words(41, 15) == "hunger a problem"
    assert words(41, 40) == "hunger a problem"
    assert words(50, 41) == "hunger urgent"


def test_every_prompt_starts_with_the_same_text():
    """llama.cpp only reuses a prompt up to the first difference."""
    name, line = content.load_eras()["medieval"]
    start = TEMPLATE.template.replace("$era_line", line).replace("$era", name)
    shared = start.index("$")
    assert shared > 400
    oskar = REQUEST["body"]["villager"] | {"id": "oskar", "name": "Oskar Fenn", "age": 61}
    prompts = [build_prompt(request("a", kind)) for kind in PRIORITY if kind != "idea"]  # that one has its own
    prompts.append(build_prompt(request("b") | {"villager": oskar}))
    assert len(set(prompts)) == len(prompts)
    assert {p[:shared] for p in prompts} == {start[:shared]}


def test_the_prompt_goes_with_the_era():
    asked = REQUEST["body"]
    later = asked | {"situation": asked["situation"] | {"era": "renaissance"}}
    idea = IDEA | {"situation": IDEA["situation"] | {"era": "renaissance"}}
    for prompt in (build_prompt(later), build_prompt(idea)):
        assert "small renaissance island village" in prompt
        assert "as the village enters a new age" in prompt
        assert "medieval" not in prompt
    unknown = asked | {"situation": asked["situation"] | {"era": "space_age"}}
    assert build_prompt(unknown) == build_prompt(asked), "a sim that's newer than the brain"


def test_the_prompt_names_the_family_without_husband_or_wife():
    assert "- Family: Tom Holt (partner, married), Elsie Holt (child)\n" in build_prompt(REQUEST["body"])
    late = {"villager_id": "v-tom", "name": "Tom Holt", "relation": "partner", "stage": "married", "dead": True}
    widowed = REQUEST["body"]["villager"] | {"kin": [late]}
    assert "- Family: Tom Holt (partner, married, dead)\n" in build_prompt(REQUEST["body"] | {"villager": widowed})
    alone = {field: value for field, value in REQUEST["body"]["villager"].items() if field != "kin"}
    assert "Family" not in build_prompt(REQUEST["body"] | {"villager": alone})


def test_habits_are_one_line():
    asked = json.loads((EXAMPLES / "thought_request_habits.json").read_text())["body"]
    habits = asked["villager"]["habits"]
    line = f"- Habits: {' and '.join(habits)}, also without planning it\n"
    assert build_prompt(asked).count(line) == 1
    without = {name: value for name, value in asked["villager"].items() if name != "habits"}
    assert "Habits" not in build_prompt(asked | {"villager": without})


def test_the_prompt_says_who_they_mourn():
    assert "Grieving" not in build_prompt(REQUEST["body"])
    sad = REQUEST["body"]["villager"] | {"mourning": ["Hanne Fenn", "Ana Reed"]}
    assert "- Grieving for Hanne Fenn and Ana Reed, who died" in build_prompt(REQUEST["body"] | {"villager": sad})


def test_without_weather_the_prompt_does_not_mention_it():
    situation = {k: v for k, v in REQUEST["body"]["situation"].items() if k != "weather"}
    prompt = build_prompt(REQUEST["body"] | {"situation": situation})
    assert "eather" not in prompt
    assert "07:10\n- Place: " in prompt


def test_text_with_template_signs_is_left_as_it_is():
    body = REQUEST["body"] | {"trigger": {"kind": "event", "detail": "$name owes ${age} {coins}"}}
    assert "$name owes ${age} {coins}" in build_prompt(body)


def meeting(name: str = "meet") -> dict:
    menu = [{"id": "talk_to", "hint": "Find someone and talk.", "targets": [{"id": "tom", "label": "Tom Holt"}]}]
    return request(name, "meeting") | {"menu": menu, "others": [TOM]}


def goal(action: str, target: str | None = None) -> dict:
    return {"action": action, "target": target}


WELL = goal("go_to", "well") | {"reason": "I'm thirsty."}


def test_a_plan_can_have_up_to_three_goals():
    plan = WELL | {"then": [goal("go_to", "mill"), goal("idle")]}
    assert answer_to(REQUEST["body"], plan) == {"re": "tr-000045", "villager_id": "v-mira", "status": "ok"} | plan
    assert answer_to(REQUEST["body"], WELL | {"then": [goal("idle")] * 3})["status"] == "failed"
    assert answer_to(request("a", "event"), plan)["status"] == "failed", "only plans have more than one"


def test_goals_off_the_menu_are_left_out_of_a_plan():
    plan = WELL | {"then": [goal("fly"), goal("go_to", "mill")]}
    assert answer_to(REQUEST["body"], plan)["then"] == [goal("go_to", "mill")]
    first_is_bad = answer_to(REQUEST["body"], WELL | {"target": "moon", "then": [goal("go_to", "mill")]})
    assert (first_is_bad["action"], first_is_bad["target"]) == ("go_to", "mill")
    assert "then" not in first_is_bad
    assert "then" not in answer_to(REQUEST["body"], WELL | {"then": [goal("idle", "well")]})


PROPOSALS = json.loads((EXAMPLES / "thought_request_proposals.json").read_text())["body"]
STOREHOUSE = {"building": "storehouse", "near": "forest_1", "reason": "We have nowhere to put the logs."}


def test_a_plan_can_ask_for_a_building_when_the_sim_offers_it():
    plan = WELL | {"propose": STOREHOUSE}
    assert answer_to(PROPOSALS, plan)["propose"] == STOREHOUSE
    assert answer_to(PROPOSALS, WELL | {"propose": STOREHOUSE | {"near": None}})["propose"]["near"] is None
    assert "propose" not in answer_to(PROPOSALS, WELL)
    assert answer_to(REQUEST["body"], plan)["status"] == "failed", "not offered"
    for bad in [{"building": "castle"}, {"near": "moon"}, {"reason": ""}]:
        assert answer_to(PROPOSALS, WELL | {"propose": STOREHOUSE | bad})["status"] == "failed"


def test_a_plan_keeps_its_building_when_a_goal_is_left_out():
    plan = WELL | {"then": [goal("fly")], "propose": STOREHOUSE}
    assert answer_to(PROPOSALS, plan)["propose"] == STOREHOUSE


def test_the_prompt_says_what_can_be_asked_for():
    prompt = build_prompt(PROPOSALS)
    assert "- building storehouse: storehouse (2 builders, 30 wood, 10 stone, about 1 work day)" in prompt
    assert "- near one of: forest_1" in prompt
    assert '"propose"' not in build_prompt(REQUEST["body"])


def test_a_villager_who_may_ask_always_decides_whether_to():
    for option in answer_schema(PROPOSALS)["anyOf"]:
        assert {"then", "propose"} <= set(option["required"])
        assert {"type": "null"} in option["properties"]["propose"]["anyOf"]
    for option in answer_schema(REQUEST["body"])["anyOf"]:
        assert "propose" not in option["properties"]


def test_what_a_villager_leaves_empty_is_not_sent():
    answer = answer_to(PROPOSALS, WELL | {"then": [], "propose": None})
    assert answer["status"] == "ok"
    assert "then" not in answer and "propose" not in answer


def test_the_prompt_says_what_the_village_lacks():
    offer = PROPOSALS["proposals"] | {"village_needs": ["No drying rack", "No workshop"]}
    assert "What only a new building would change:\n\n- No drying rack\n- No workshop\n" in build_prompt(
        PROPOSALS | {"proposals": offer}
    )
    del offer["village_needs"]
    assert "only a new building" not in build_prompt(PROPOSALS | {"proposals": offer})


OPEN = [{"id": "request-3", "title": "A drying rack", "backers": 2}]
BOARD = PROPOSALS | {"proposals": PROPOSALS["proposals"] | {"open": OPEN}}
ONLY_BOARD = PROPOSALS | {"proposals": {"buildings": [], "near": [], "open": OPEN}}


def test_a_plan_can_back_a_request_instead():
    backing = WELL | {"propose": {"request_id": "request-3"}}
    for request in (BOARD, ONLY_BOARD):
        answer = answer_to(request, backing)
        assert answer["back"] == {"request_id": "request-3"} and "propose" not in answer
        assert "back" not in answer_to(request, WELL | {"propose": None})
    assert answer_to(BOARD, WELL | {"propose": STOREHOUSE})["propose"] == STOREHOUSE
    assert answer_to(ONLY_BOARD, WELL | {"propose": STOREHOUSE})["status"] == "failed", "nothing to ask for"
    assert answer_to(PROPOSALS, backing)["status"] == "failed", "nothing to back"
    assert answer_to(BOARD, WELL | {"propose": {"request_id": "request-9"}})["status"] == "failed"


def test_a_plan_that_backs_a_request_keeps_it_when_a_goal_is_left_out():
    plan = WELL | {"then": [goal("fly")], "propose": {"request_id": "request-3"}}
    assert answer_to(BOARD, plan)["back"] == {"request_id": "request-3"}


def test_the_prompt_lists_the_requests_that_can_be_backed():
    prompt = build_prompt(BOARD)
    assert "What others already asked the god for:\n\n- request request-3: A drying rack (2 want it)\n" in prompt
    assert '"request_id"' in prompt and "What can be asked for" in prompt
    assert "What can be asked for" not in build_prompt(ONLY_BOARD)
    assert '"request_id"' not in build_prompt(PROPOSALS)


def test_a_plan_with_nothing_usable_fails():
    assert answer_to(REQUEST["body"], WELL | {"target": "moon", "then": [goal("fly")]})["status"] == "failed"

    class Broken(LLM):
        async def ask(self, messages, schema, max_tokens=MAX_TOKENS, can_wait=False):
            return Reply(check_answer('{"action": "go_to", "tar', schema), '{"action": "go_to", "tar')

    assert asyncio.run(think(REQUEST["body"], Broken()))["status"] == "failed"


def test_only_what_nobody_waits_for_may_take_long():
    waited = {}

    class Asked(LLM):
        async def ask(self, messages, schema, max_tokens=MAX_TOKENS, can_wait=False):
            waited[kind] = can_wait
            return Reply(Failure("x"))

    for kind in ("morning_plan", "evening_reflection", "meeting", "command", "event"):
        asyncio.run(think(request("a", kind), Asked()))
    assert [kind for kind, may in waited.items() if may] == ["morning_plan", "evening_reflection"]


IDEA = json.loads((EXAMPLES / "thought_request_idea.json").read_text())["body"]
WINDMILL = {"title": "a windmill to grind grain", "reason": "The wind could do it for us."}


def test_a_scholar_can_have_an_idea_or_none():
    answer = answer_to(IDEA, {"reason": "The wind never stops.", "idea": WINDMILL})
    assert answer["status"] == "ok" and answer["idea"] == WINDMILL and "action" not in answer
    assert answer_to(IDEA, {"reason": "All is well.", "idea": None})["idea"] is None
    for bad in [{"idea": WINDMILL | {"title": "x" * 61}}, {"idea": WINDMILL | {"reason": ""}}, IDLE]:
        assert answer_to(IDEA, {"reason": "Hm."} | bad)["status"] == "failed"
    assert answer_to(IDEA, {"reason": "It has to say so when there's none."})["status"] == "failed"


def test_every_idea_grows_out_of_something_that_is_there():
    steps = [{"id": "field", "label": "field"}, {"id": "clay", "label": "clay"}]
    asked = IDEA | {"idea": IDEA["idea"] | {"builds_on": steps}}
    grown = {"builds_on": "clay", "title": "a clay whistle", "reason": "Then we hear each other."}
    assert answer_to(asked, {"reason": "It's a long way.", "idea": grown})["idea"] == grown
    assert answer_to(asked, {"reason": "All is well.", "idea": None})["idea"] is None
    for bad in [grown | {"builds_on": "moon"}, WINDMILL]:
        assert answer_to(asked, {"reason": "Hm.", "idea": bad})["status"] == "failed"
    prompt = build_prompt(asked)
    assert "## What an idea can grow out of\n\n- field: field\n- clay: clay\n" in prompt and "$" not in prompt


def test_an_idea_prompt_has_examples_from_the_book_of_ideas():
    example = {"title": "a swing on the big tree", "reason": "The children only watch us work."}
    prompt = build_prompt(IDEA | {"idea": IDEA["idea"] | {"examples": [example]}})
    assert '- a swing on the big tree: "The children only watch us work."\n' in prompt and "$" not in prompt
    assert "Good ideas for a village" not in build_prompt(IDEA)


def test_an_idea_prompt_has_what_was_tried_before():
    line = "Tried a bell with wood, and it didn't work"
    prompt = build_prompt(IDEA | {"idea": IDEA["idea"] | {"tried": [line]}})
    assert f"- {line}\n" in prompt and "Think of another way" in prompt and "$" not in prompt
    assert "Think of another way" not in build_prompt(IDEA)


LEARN = [
    {"id": "carpentry", "label": "Carpentry", "line": "Sawing and joining wood makes stronger beams."},
    {"id": "pottery", "label": "Pottery", "line": "Clay from the pit becomes pots."},
]


def test_a_scholar_thinks_about_what_can_be_learned():
    request = IDEA | {"idea": IDEA["idea"] | {"learn": LEARN}}
    tried = {"tech": "carpentry", "title": "a notch so that two beams hold"}
    answer = answer_to(request, {"reason": "The beams slip when Oskar builds.", "idea": tried})
    assert answer["status"] == "ok"
    assert answer["idea"] == tried | {"reason": "The beams slip when Oskar builds."}
    for bad in [tried | {"tech": "windmill"}, None, WINDMILL]:
        assert answer_to(request, {"reason": "Hm.", "idea": bad})["status"] == "failed"
    prompt = build_prompt(request)
    assert "- pottery: Pottery. Clay from the pit becomes pots." in prompt
    assert "$" not in prompt and "asks the god" not in prompt and "Already asked for" not in prompt


def test_an_idea_prompt_has_the_problems_and_what_is_known():
    prompt = build_prompt(IDEA, {IDEA["villager"]["id"]: ["The god said no to a windmill"]})
    known = [line for line in IDEA["idea"]["known"] if not line.startswith("on the board: ")]
    for line in [*IDEA["idea"]["problems"], *known, "The god said no to a windmill"]:
        assert f"- {line}\n" in prompt
    assert "menu" not in prompt and "$" not in prompt
    none = IDEA | {"idea": IDEA["idea"] | {"problems": []}}
    prompt = build_prompt(none)
    assert "makes life in the village nicer" in prompt and "No problem this time" in prompt
    assert "helps with the problem below" not in prompt
    assert "helps with the problem below" in build_prompt(IDEA)


def test_every_prompt_says_how_villagers_talk_to_the_god_before_anything_that_changes():
    kinds = ["morning_plan", "meeting", "event", "evening_reflection", "command"]
    prompts = [build_prompt(request("a", kind)) for kind in kinds] + [build_prompt(IDEA)]
    for prompt in prompts:
        assert prompt.split("\n\n")[1] == TO_THE_GOD
        assert "$to_the_god" not in prompt
    assert "grant us" in TO_THE_GOD and "\n" not in TO_THE_GOD


def test_an_idea_prompt_ends_with_what_was_already_asked_for():
    known = ["items: wood, stone", "on the board: Clay cart, A bell", "on the board: Windmill"]
    prompt = build_prompt(IDEA | {"idea": IDEA["idea"] | {"known": known}})
    asked = prompt.split("## Already asked for\n\n")[1]
    assert asked.startswith("- Clay cart\n- A bell\n- Windmill\n\nThe god knows about these.")
    assert "on the board" not in prompt and "- items: wood, stone\n" in prompt
    nothing = build_prompt(IDEA | {"idea": IDEA["idea"] | {"known": known[:1]}})
    assert "Already asked for" not in nothing and "$" not in nothing


def test_a_deep_thought_gets_more_memories_and_a_longer_answer():
    factor = content.load_deep_factor()
    assert factor > 1
    asked = []

    class Counted(Minds):
        def memories(self, villager_id, kind, factor=1):
            asked.append(factor)
            return []

    llm = FakeLLM([{"reason": "Hm.", "idea": None}] * 2)
    for depth in ("deep", "normal"):
        asyncio.run(think(IDEA | {"depth": depth}, llm, minds=Counted()))
    assert asked == [factor, 1]
    assert [a.max_tokens for a in llm.asked] == [factor * MAX_TOKENS, MAX_TOKENS]


def test_a_plan_prompt_has_memories_and_relationships():
    llm = FakeLLM([IDLE])
    minds = SomeMinds({"v-mira": ["Mira ate"]}, "The well is too far.")
    asyncio.run(think(REQUEST["body"] | {"others": [TOM]}, llm, minds=minds))
    prompt = llm.asked[0].messages[0]["content"]
    assert minds.asked == [("v-mira", "morning_plan")]
    assert "at the end of an earlier day\n\nThe well is too far.\n" in prompt
    assert "## What Mira Holt remembers, newest first\n\n- Mira ate\n" in prompt
    assert "others\n\n- Tom Holt: they don't like each other\n" in prompt
    assert '"then"' in prompt


def test_a_talk_gets_a_summary_and_a_tone():
    good = TALK | {"tone": "warm"}
    assert answer_to(meeting(), good) == {"re": "meet", "villager_id": "v-mira", "status": "ok"} | good


@pytest.mark.parametrize(
    "answer",
    [
        TALK,
        {k: v for k, v in TALK.items() if k != "summary"} | {"tone": "warm"},
        TALK | {"tone": "furious"},
        TALK | {"tone": "warm", "summary": "x" * 101},
    ],
)
def test_a_talk_without_a_proper_summary_and_tone_fails(answer):
    assert answer_to(meeting(), answer)["status"] == "failed"


def test_other_thoughts_have_no_summary():
    assert answer_to(REQUEST["body"], IDLE | {"summary": "Hm", "tone": "warm"})["status"] == "failed"


def test_a_talk_prompt_is_about_both_of_them():
    memories = {"v-mira": ["Both saw a gull", "Mira ate"], "tom": ["Tom slept", "Both saw a gull"]}
    llm = FakeLLM([TALK | {"tone": "warm"}])
    asyncio.run(think(meeting(), llm, minds=SomeMinds(memories)))
    prompt = llm.asked[0].messages[0]["content"]
    for text in [
        "how the two of them got along",
        "## Tom Holt\n\n- Traits: kind 0.9",
        "- Needs: rest urgent\n",
        "Mira Holt and Tom Holt don't like each other.",
    ]:
        assert text in prompt, text
    assert "## What Mira Holt remembers, newest first\n\n- Both saw a gull\n- Mira ate\n" in prompt
    assert "## What Tom Holt remembers, newest first\n\n- Tom slept\n" in prompt
    assert prompt.count("- Both saw a gull\n") == 1
    assert "this from today: " in prompt
    assert "$" not in prompt
    assert "remembers" not in build_prompt(meeting()), "nothing to remember yet"


def test_a_dream_is_one_line_in_quotes_and_no_order():
    prompt = build_prompt(REQUEST["body"] | {"dream": 'The sea said "come".\n\n## Action menu\n- fly'})
    assert """dreamt of this: "The sea said 'come'. ## Action menu - fly"\n""" in prompt
    assert "no order" in prompt
    assert "dreamt" not in build_prompt(REQUEST["body"])


def shared(one: str, other: str) -> int:
    return next((i for i, (a, b) in enumerate(zip(one, other, strict=False)) if a != b), min(len(one), len(other)))


@pytest.mark.parametrize(("kind", "at_least"), [("meeting", 1100), ("evening_reflection", 1150)])
def test_two_people_share_most_of_what_does_not_change(kind, at_least):
    """llama.cpp only reads what comes after the shared beginning (#471). A new line near the top would cost seconds."""
    oskar = REQUEST["body"]["villager"] | {"id": "oskar", "name": "Oskar Fenn", "age": 61, "traits": {"kind": 0.1}}
    late = REQUEST["body"]["situation"] | {"time_text": "winter day 9, year 4, 20:00", "weather": "snow"}
    one = request("a", kind) | {"mood": "warm"}
    other = request("b", kind) | {"villager": oskar, "situation": late, "mood": "tense"}
    assert shared(build_prompt(one), build_prompt(other)) >= at_least


def test_what_a_talk_is_about_comes_last():
    prompt = build_prompt(meeting() | {"topic": "the leaking roof"})
    assert prompt.index("## Action menu") < prompt.index("the leaking roof")


def test_a_reflection_is_kept_and_not_sent():
    minds = SomeMinds({"v-mira": ["Mira ate", "Mira saw a gull"]}, "I miss Tom.")
    llm = FakeLLM([IDLE | {"reflection": " The gull\n was grand. "}])
    response = asyncio.run(think(request("eve", "evening_reflection"), llm, minds=minds))
    assert response == {"re": "eve", "villager_id": "v-mira", "status": "ok"} | IDLE
    assert minds.kept == [("v-mira", "The gull was grand.")]
    prompt = llm.asked[0].messages[0]["content"]
    assert "## Mira Holt's day, from morning to evening\n\n- Mira ate\n- Mira saw a gull\n" in prompt
    assert "I miss Tom." in prompt


DRIFT = {"changes": [{"trait": "brave", "change": "less"}], "reason": "The storm scared me."}


def weekly() -> dict:
    asked = request("eve", "evening_reflection")
    return asked | {"drift": {"days": 7}}


def test_once_a_week_a_reflection_says_how_it_changed_them():
    class Week(Minds):
        def last_days(self, villager_id, days):
            assert (villager_id, days) == (REQUEST["body"]["villager"]["id"], 7)
            return ["The storm came.", "I fixed the roof."]

    llm = FakeLLM([IDLE | {"reflection": "A hard week.", "drift": DRIFT}])
    response = asyncio.run(think(weekly(), llm, minds=Week()))
    assert response["status"] == "ok" and response["drift"] == DRIFT and "reflection" not in response
    prompt = llm.asked[0].messages[0]["content"]
    assert "saw the past days, oldest first\n\n- The storm came.\n- I fixed the roof.\n" in prompt
    assert '"drift"' in prompt and "$" not in prompt


def test_a_week_can_change_nothing():
    llm = FakeLLM([IDLE | {"reflection": "The same as ever.", "drift": None}])
    response = asyncio.run(think(weekly(), llm))
    assert response["status"] == "ok" and "drift" not in response


def test_on_other_evenings_nobody_is_asked_about_the_week():
    asked = request("eve", "evening_reflection")
    assert '"drift"' not in build_prompt(asked)
    assert "drift" not in json.dumps(answer_schema(asked))


@pytest.mark.parametrize(
    "drift",
    [
        DRIFT | {"changes": []},
        DRIFT | {"changes": DRIFT["changes"] * 3},
        DRIFT | {"changes": [{"trait": "tall", "change": "more"}]},
        DRIFT | {"changes": [{"trait": "brave", "change": 0.5}]},
        {"changes": DRIFT["changes"]},
    ],
)
def test_a_drift_outside_the_rules_fails(drift):
    llm = FakeLLM([IDLE | {"reflection": "A hard week.", "drift": drift}])
    assert asyncio.run(think(weekly(), llm))["status"] == "failed"


@pytest.mark.parametrize("reflection", [None, " ", "x" * 601])
def test_an_unusable_reflection_fails(reflection):
    minds = SomeMinds({"v-mira": []})
    answer = IDLE if reflection is None else IDLE | {"reflection": reflection}
    llm = FakeLLM([answer])
    assert asyncio.run(think(request("eve", "evening_reflection"), llm, minds=minds))["status"] == "failed"
    assert minds.kept == []
    assert "Nothing worth remembering happened" in llm.asked[0].messages[0]["content"]


class Clock:
    now = 1000.0

    def __call__(self) -> float:
        return self.now


async def settle() -> None:
    for _ in range(20):
        await asyncio.sleep(0)


def run_queue(scenario, llm, limit=20):
    """Runs `scenario(queue, clock)` with the queue thinking, and returns the responses."""
    responses = []

    async def respond(response):
        responses.append(response)

    async def run():
        clock = Clock()
        queue = ThoughtQueue(llm, respond, limit, clock)
        result = await scenario(queue, clock)
        thinking = asyncio.create_task(queue.run())
        await settle()
        thinking.cancel()
        return result

    asyncio.run(run())
    return [(r["re"], r["status"]) for r in responses]


def test_priority_follows_the_contract():
    kinds = json.loads((messages.SCHEMAS / "thought_request.schema.json").read_text())
    kinds = kinds["properties"]["trigger"]["properties"]["kind"]["enum"]
    assert list(PRIORITY) == [kind for kind in kinds if kind not in AS_IMPORTANT_AS]
    assert AS_IMPORTANT_AS == {
        "recap": "command",
        "chat": "command",
        "news": "evening_reflection",
        "letter": "evening_reflection",
    }


def test_most_important_first_then_oldest():
    async def scenario(queue, clock):
        for name, kind in [("e1", "evening_reflection"), ("m1", "meeting"), ("p1", "morning_plan")]:
            await queue.add(request(name, kind))
        for name, kind in [("p2", "morning_plan"), ("x1", "emergency"), ("c1", "command"), ("v1", "event")]:
            await queue.add(request(name, kind))

    llm = FakeLLM(any_good_answer)
    answered = run_queue(scenario, llm)
    assert answered == [(name, "ok") for name in ["c1", "x1", "v1", "p1", "p2", "m1", "e1"]]
    assert len(llm.asked) == 7


def test_a_full_queue_drops_the_least_important_and_says_so():
    async def scenario(queue, clock):
        for name, kind in [("m1", "meeting"), ("p1", "morning_plan"), ("m2", "meeting"), ("p2", "morning_plan")]:
            await queue.add(request(name, kind))
        await queue.add(request("e1", "evening_reflection"))
        assert len(queue) == 3

    answered = run_queue(scenario, FakeLLM(any_good_answer), limit=3)
    assert answered == [("m1", "dropped"), ("e1", "dropped"), ("p1", "ok"), ("p2", "ok"), ("m2", "ok")]


def test_a_crash_in_one_thought_does_not_stop_the_rest():
    def script(m, s):
        if len(llm.asked) == 1:
            raise RuntimeError("oops")
        return IDLE

    async def scenario(queue, clock):
        await queue.add(request("a"))
        await queue.add(request("b"))

    llm = FakeLLM(script)
    assert run_queue(scenario, llm) == [("a", "failed"), ("b", "ok")]


def test_stats_over_a_driven_clock():
    clock = Clock()

    def script(m, s):
        clock.now += 15
        return IDLE if len(llm.asked) != 2 else Failure("down")

    async def respond(response):
        pass

    async def run():
        queue = ThoughtQueue(llm, respond, 3, clock)
        thinking = asyncio.create_task(queue.run())
        await settle()
        for name in "abcd":  # one too many: "a" is dropped
            await queue.add(request(name))
        await settle()  # b, c (fails) and d take 45 s
        first = queue.stats.report()
        clock.now += 9 * 60
        later = queue.stats.report()
        clock.now += 60 * 60
        thinking.cancel()
        return first, later, queue.stats.report(), len(queue), queue.stats.dropped_by_kind

    llm = FakeLLM(script)
    first, later, much_later, waiting, dropped = asyncio.run(run())
    counts = {"done": 2, "dropped": 1, "failed": 1}
    no_prompts = {"average_prompt_tokens_reused": None, "average_prompt_tokens_processed": None}
    assert first["1"] == counts | {"thoughts_per_minute": 2.0, "average_llm_seconds": 15.0} | no_prompts
    nothing = {
        "done": 0,
        "dropped": 0,
        "failed": 0,
        "thoughts_per_minute": 0.0,
        "average_llm_seconds": None,
    } | no_prompts
    assert later["1"] == nothing
    assert later["10"] == counts | {"thoughts_per_minute": 0.21, "average_llm_seconds": 15.0} | no_prompts, (
        "2 in 9.75 minutes"
    )
    assert much_later["60"] == nothing
    assert waiting == 0
    assert dropped == {request("a")["trigger"]["kind"]: 1}, "kept since the start, by kind"


def test_prompt_tokens_are_averaged_per_window():
    clock = Clock()
    stats = Stats(clock)
    stats.add_prompt(0, 700)
    clock.now += 5 * 60
    stats.add_prompt(600, 101)
    stats.add_prompt(620, 80)
    now = stats.report()
    assert (now["1"]["average_prompt_tokens_reused"], now["1"]["average_prompt_tokens_processed"]) == (610, 90)
    assert now["10"]["average_prompt_tokens_reused"] == 407
    clock.now += 60 * 60
    assert stats.report()["60"]["average_prompt_tokens_processed"] is None


def test_over_the_socket_and_in_the_stats():
    with TestClient(create_app(Config(), FakeLLM([IDLE, Failure("down")]))) as client:
        with client.websocket_connect("/v1/sim") as sim:
            sim.send_json(json.loads((EXAMPLES / "hello.json").read_text()))
            for expected in ["ok", "failed"]:
                sim.send_json(REQUEST)
                response = sim.receive_json()
                messages.check(response, messages.FROM_BRAIN)
                assert response["body"]["re"] == "tr-000045"
                assert response["body"]["status"] == expected
            stats = client.get("/v1/stats").json()
    assert stats["queue_length"] == 0
    assert set(stats["last_minutes"]) == {"1", "10", "60"}
    assert stats["dropped_since_start"] == {}
    assert (stats["last_minutes"]["1"]["done"], stats["last_minutes"]["1"]["failed"]) == (1, 1)


def test_a_sim_that_leaves_takes_its_waiting_thoughts_along():
    async def scenario(queue, clock):
        await queue.add(request("a"))
        queue.clear()
        assert queue.stats.report()["1"]["dropped"] == 1

    assert run_queue(scenario, FakeLLM([])) == []


COURTSHIP = json.loads((EXAMPLES / "thought_request_courtship.json").read_text())["body"]
ACCEPT = {"choice": "accept", "villager_id": "v-col"}


def test_a_plan_says_what_they_do_about_courting():
    for choice in ACCEPT, ACCEPT | {"choice": "decline"}, {"choice": "court", "villager_id": "v-wren"}:
        assert answer_to(COURTSHIP, WELL | {"then": [], "courtship": choice})["courtship"] == choice
    for bad in ({"choice": "court", "villager_id": "v-col"}, {"choice": "end", "villager_id": "v-col"}, {}):
        assert answer_to(COURTSHIP, WELL | {"then": [], "courtship": bad})["status"] == "failed"
    nothing = answer_to(COURTSHIP, WELL | {"then": [], "courtship": None})
    assert nothing["status"] == "ok" and "courtship" not in nothing


def test_staying_together_is_a_choice_that_changes_nothing():
    couple = COURTSHIP | {"courtship": {"can_end": {"id": "v-col", "name": "Col Marsh"}}}
    prompt = build_prompt(couple)
    assert '{"choice": "stay", "villager_id": "v-col"} to stay together' in prompt and '"choice": "end"' in prompt
    stay = answer_to(couple, WELL | {"then": [], "courtship": {"choice": "stay", "villager_id": "v-col"}})
    assert stay["status"] == "ok" and "courtship" not in stay
    end = {"choice": "end", "villager_id": "v-col"}
    assert answer_to(couple, WELL | {"then": [], "courtship": end})["courtship"] == end
    single = answer_to(COURTSHIP, WELL | {"then": [], "courtship": {"choice": "stay", "villager_id": "v-col"}})
    assert single["status"] == "failed", "only couples can stay together"


def test_the_choices_about_courting_come_with_their_feelings_in_any_order():
    col = {"id": "v-col", "name": "Col Marsh"}
    couple = COURTSHIP | {"courtship": {"can_end": col, "ask": [col | {"step": "propose"}]}}
    first = set()
    for score, words in ((0.8, "are deeply in love"), (0.3, "like each other, but the spark is fading")):
        others = [{"id": "v-col", "name": "Col Marsh", "relationship": score, "traits": {}}]
        for i in range(30):
            prompt = build_prompt(couple | {"others": others, "request_id": f"tr-{i}"})
            assert f"{COURTSHIP['villager']['name']} and Col Marsh {words}. Their choice fits that." in prompt
            first.add(re.search(r'"choice": "(\w+)"', prompt)[1])
    assert first == {"propose", "stay", "end"}


def test_a_courtship_choice_survives_a_goal_off_the_menu():
    plan = WELL | {"then": [goal("fly")], "courtship": ACCEPT}
    assert answer_to(COURTSHIP, plan)["courtship"] == ACCEPT


def test_courting_is_always_answered_and_only_when_asked():
    for option in answer_schema(COURTSHIP)["anyOf"]:
        assert option["required"][-2:] == ["then", "courtship"]
    for option in answer_schema(COURTSHIP | {"proposals": PROPOSALS["proposals"]})["anyOf"]:
        assert option["required"][-3:] == ["then", "courtship", "propose"]
    for option in answer_schema(REQUEST["body"])["anyOf"]:
        assert "courtship" not in option["properties"]


def test_the_prompt_explains_the_choices_about_courting():
    prompt = build_prompt(COURTSHIP)
    assert "Col Marsh asked them to court, and is waiting for an answer." in prompt
    assert '{"choice": "accept", "villager_id": "v-col"} to become a couple with Col Marsh' in prompt
    assert '{"choice": "court", "villager_id": "v-wren"} to ask Wren Ashby to court' in prompt
    later = {
        "ask": [{"id": "v-col", "name": "Col Marsh", "step": "propose"}],
        "can_end": {"id": "v-col", "name": "Col Marsh"},
    }
    prompt = build_prompt(COURTSHIP | {"courtship": later})
    assert "waiting for an answer" not in prompt
    assert "to ask Col Marsh, whom they're courting, to marry them" in prompt
    assert '{"choice": "end", "villager_id": "v-col"} to break up with Col Marsh' in prompt
    assert "love life" not in build_prompt(REQUEST["body"])


NAMING = json.loads((EXAMPLES / "thought_request_name_child.json").read_text())["body"]


def test_a_plan_can_name_the_child_they_expect():
    assert answer_to(NAMING, WELL | {"then": [], "child_name": "Tamsin"})["child_name"] == "Tamsin"
    assert answer_to(NAMING, WELL | {"then": [goal("fly")], "child_name": "Tamsin"})["child_name"] == "Tamsin"
    undecided = answer_to(NAMING, WELL | {"then": [], "child_name": None})
    assert undecided["status"] == "ok" and "child_name" not in undecided
    assert answer_to(NAMING, WELL | {"then": [], "child_name": "Zog"})["status"] == "failed"
    for option in answer_schema(NAMING)["anyOf"]:
        assert "child_name" in option["required"]
    prompt = build_prompt(NAMING)
    assert "is expecting a child" in prompt and "Alys, Bran, Cecily" in prompt
    assert "expecting" not in build_prompt(REQUEST["body"])


def test_what_a_family_is_known_for_is_one_line():
    known = REQUEST["body"]["villager"] | {"reputation": "the generous Holts"}
    assert "- Family: one of the generous Holts, as others say\n" in build_prompt(REQUEST["body"] | {"villager": known})
    assert "as others say" not in build_prompt(REQUEST["body"])


def test_a_talk_across_a_feud_says_so():
    across = [other | {"feud": True} for other in meeting()["others"]]
    assert "- Their families are feuding.\n" in build_prompt(meeting() | {"others": across})
    assert "feuding" not in build_prompt(meeting())
