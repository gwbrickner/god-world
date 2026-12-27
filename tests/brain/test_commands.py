"""Typed commands: the plan, the line Graeson confirms, and the orders."""

import asyncio
import json
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from godworld_brain import content, messages
from godworld_brain.app import create_app
from godworld_brain.commands import PLAN_LIFE_SECONDS, TOO_BUSY, TOO_OLD, Commands
from godworld_brain.config import Config
from godworld_brain.content import Order
from godworld_brain.fake_llm import FakeLLM
from godworld_brain.interpreter import CannotDo, Interpreter
from godworld_brain.llm import Failure, check_answer
from godworld_brain.thought_queue import ThoughtQueue

ROOT = Path(__file__).resolve().parents[2]
EXAMPLES = ROOT / "tests/contracts/examples"

NAMES = {"mira": "Mira Holt", "tom": "Tom Holt", "ana": "Ana Reed", "jory": "Jory Reed"}
VILLAGERS = [{"id": i, "name": n, "family": n.split()[1].lower()} for i, n in NAMES.items()]
PLACES = [
    {"id": "well", "label": "The well"},
    {"id": "food_store", "label": "Food store"},
    {"id": "holt_house", "label": "Holt house"},
]
STOREHOUSE = "2 builders, 30 wood, 10 stone, about 1 work day"
BUILDINGS = [
    {"id": "storehouse", "label": "storehouse", "detail": STOREHOUSE},
    {"id": "house", "label": "house", "detail": "3 builders"},
]
MENU = [
    {"id": "carry_on", "hint": "Back to their routine."},
    {"id": "go_home", "hint": "Walk home."},
    {"id": "go_to", "hint": "Walk to a place.", "targets": PLACES},
    {"id": "work_as", "hint": "Give a job.", "targets": [{"id": "builder", "label": "builder"}]},
    {"id": "any_work", "hint": "Take back a job."},
    {"id": "build", "hint": "Build.", "targets": BUILDINGS, "near": PLACES},
]
ORDERS = content.load_orders()
START_MINUTE = 360  # 06:00
SEVEN = 60  # the tick at 07:00


def command(text="go", scope=None, **changes) -> dict:
    body = {"command_id": "cmd-1", "text": text, "source": "pc", "scope": scope or {"all": True}}
    return body | {"villagers": VILLAGERS, "menu": MENU} | changes


def order(who="everyone", action="go_to", target="well", until=None) -> dict:
    return {"who": who, "action": action, "target": target, "until": until}


def answer(*orders: dict, cannot=None) -> dict:
    return {"orders": list(orders), "cannot": cannot}


def plan(reply: dict | Failure, body: dict | None = None, tick=SEVEN, orders=ORDERS) -> tuple[str, list[dict]]:
    interpreter = Interpreter(FakeLLM([reply]), orders, START_MINUTE)
    summary, planned, powers = asyncio.run(interpreter.plan(body or command(), tick))
    assert powers == []
    message = {"re": "cmd-1", "summary": summary, "orders": planned}
    messages.check({"v": 1, "type": "command_plan", "id": "b", "tick": 0, "body": message}, messages.FROM_BRAIN)
    return summary, planned


def refusal(reply: dict | Failure, body: dict | None = None) -> str:
    with pytest.raises(CannotDo) as e:
        plan(reply, body)
    return str(e.value)


def test_the_sims_content_is_read():
    go_to = json.loads((ROOT / "content/orders/go_to.json").read_text())
    assert ORDERS["go_to"] == Order("Go to", True, go_to["readback"], "place")
    assert not ORDERS["carry_on"].can_wait
    config = json.loads((ROOT / "content/config/world.json").read_text())
    assert content.load_start_minute() == config["start_minute_of_day"]


def test_everyone_to_the_well():
    everyone = {"scope": {"all": True}, "action": "go_to", "target": "well"}
    assert plan(answer(order())) == ("All 4 villagers walk to the well", [everyone])
    assert plan(answer(order(list(NAMES)))) == ("All 4 villagers walk to the well", [everyone])


@pytest.mark.parametrize(
    ("given", "summary"),
    [
        (order(["ana"], target="food_store"), "Ana walks to the food store"),
        (order(["tom", "mira", "tom"], target="holt_house"), "Mira and Tom walk to the Holt house"),
        (order(["mira", "tom", "ana"], "go_home", None), "Mira, Tom and Ana go home"),
        (order(["jory"], "go_home", None), "Jory goes home"),
        (order("everyone", "carry_on", None), "All 4 villagers go back to their own routine"),
        (order(["jory"], "carry_on", None), "Jory goes back to their own routine"),
        (order(["tom"], "work_as", "builder"), "Tom works as a builder from now on"),
        (order(["mira", "tom"], "work_as", "builder"), "Mira and Tom work as a builder from now on"),
        (order(["tom"], "any_work", None), "Tom does whatever work is needed again"),
    ],
)
def test_the_summary_reads_the_orders_back(given, summary):
    assert plan(answer(given))[0] == summary


@pytest.mark.parametrize(
    ("until", "tick", "minutes", "text"),
    [
        ({"day": "today", "time": "12:00"}, SEVEN, 300, "until 12:00"),
        ({"day": "tomorrow", "time": "06:00"}, SEVEN, 1380, "until 06:00 tomorrow"),
        ({"day": "today", "time": "06:00"}, SEVEN, 1380, "until 06:00 tomorrow"),
        ({"day": "today", "time": "07:00"}, SEVEN, 1440, "until 07:00 tomorrow"),
        ({"day": "tomorrow", "time": "00:00"}, SEVEN, 1020, "until 00:00 tomorrow"),
        ({"amount": 90, "unit": "minutes"}, SEVEN, 90, "until 08:30"),
        ({"amount": 2, "unit": "hours"}, SEVEN + 1440 * 5, 120, "until 09:00"),
        ({"amount": 3, "unit": "days"}, SEVEN, 4320, "until 07:00 in 3 days"),
    ],
)
def test_end_times_become_ticks(until, tick, minutes, text):
    summary, orders = plan(answer(order(["mira", "tom"], until=until)), tick=tick)
    assert orders[0]["until_tick"] == tick + minutes
    assert summary == f"Mira and Tom wait at the well {text}"


def test_gathering_until_noon():
    gather = {"id": "gather", "hint": "Gather.", "targets": [{"id": "forest_1", "label": "The forest"}]}
    body = command("Tom and Ana gather wood until noon", menu=[*MENU, gather])
    given = order(["tom", "ana"], "gather", "forest_1", {"day": "today", "time": "12:00"})
    summary, orders = plan(answer(given), body)
    assert summary == "Tom and Ana gather at the forest until 12:00"
    who = {"villagers": ["tom", "ana"]}
    assert orders == [{"scope": who, "action": "gather", "target": "forest_1", "until_tick": 360}]
    assert plan(answer(order(["ana"], "gather", "forest_1")), body)[0] == "Ana gathers at the forest"


def build(who="everyone", target="storehouse", near=None) -> dict:
    return order(who, "build", target) | {"near": near}


@pytest.mark.parametrize(
    ("given", "summary"),
    [
        (build(near="well"), f"Build a storehouse near the well: {STOREHOUSE}"),
        (build(), f"Build a storehouse: {STOREHOUSE}"),
        (build(["tom"], near="holt_house"), f"Tom builds a storehouse near the Holt house: {STOREHOUSE}"),
        (build(["ana", "tom"], near="well"), f"Tom and Ana build a storehouse near the well: {STOREHOUSE}"),
    ],
)
def test_a_building_is_read_back_with_the_sims_numbers(given, summary):
    read_back, orders = plan(answer(given))
    assert read_back == summary
    assert orders[0]["near"] == given["near"]
    assert orders[0]["target"] == "storehouse"


def test_several_buildings_in_one_command():
    summary, orders = plan(answer(build(), build(target="house"), order(["tom"], "go_home", None)))
    assert summary == f"Build a storehouse: {STOREHOUSE}. Build a house: 3 builders. Tom goes home"
    assert len(orders) == 3


def test_the_same_order_for_two_villagers_is_one_order():
    summary, orders = plan(answer(build(["ana"]), build(["tom"])))
    assert orders == [plan(answer(build(["tom", "ana"])))[1][0]], "one storehouse, not two"
    assert summary == plan(answer(build(["tom", "ana"])))[0]
    summary, orders = plan(answer(build(["ana"]), build(["tom"], target="house")))
    assert len(orders) == 2, "these really are two"
    assert len(plan(answer(build(), build()))[1]) == 2, "two for everyone can be meant"
    assert "one order at a time" in refusal(answer(order(["tom"]), order(["tom"])))


def test_staying_home_for_a_while():
    given = order(["ana"], "go_home", None, {"amount": 1, "unit": "hours"})
    assert plan(answer(given))[0] == "Ana stays home until 08:00"


def test_several_orders_and_a_part_nobody_can_do():
    given = answer(order(["ana"]), order(["tom"], "go_home", None), cannot="nobody knows how to build.")
    summary, orders = plan(given)
    assert summary == "Ana walks to the well. Tom goes home. Left out: nobody knows how to build"
    assert len(orders) == 2


ILL = {"id": "care_for", "hint": "Look after them.", "targets": [{"id": "mira", "label": "Mira Holt"}]}
MATCH = {"id": "forbid_match", "hint": "Forbid it.", "targets": [{"id": "mira", "label": "Mira Holt"}]}


@pytest.mark.parametrize(
    ("who", "summary", "scope"),
    [
        ("everyone", "Someone looks after Mira Holt", {"all": True}),
        (["mira"], "Someone looks after Mira Holt", {"all": True}),  # "make Mira better"
        (["tom"], "Tom looks after Mira Holt", {"villagers": ["tom"]}),
        (["tom", "mira"], "Tom looks after Mira Holt", {"villagers": ["tom"]}),
    ],
)
def test_one_person_looks_after_someone_and_never_themselves(who, summary, scope):
    body = command(menu=[*MENU, ILL])
    text, planned = plan(answer(order(who, "care_for", "mira")), body)
    assert (text, planned[0]["scope"]) == (summary, scope)


def test_others_can_have_orders_while_someone_looks_after_the_ill():
    given = answer(order(["tom"]), order("everyone", "care_for", "mira"))
    assert plan(given, command(menu=[*MENU, ILL]))[0] == "Tom walks to the well. Someone looks after Mira Holt"


def test_people_are_read_back_by_name_and_not_like_places():
    given = answer(order(["tom"], "forbid_match", "mira"))
    assert plan(given, command(menu=[*MENU, MATCH]))[0] == "Tom may not court Mira Holt"


def test_commands_that_give_no_orders_say_why():
    assert refusal(answer(cannot="nobody knows how to build")) == "I can't do that yet: nobody knows how to build"
    assert refusal(answer()) == "I couldn't tell what you want them to do"
    assert refusal(answer(order(["ana"]), order())) == "I can only give each villager one order at a time"
    assert refusal(Failure("no answer within 60 s")) == "I couldn't work that out: no answer within 60 s"


def test_a_summary_that_would_not_fit_is_not_cut_short():
    many = [{"id": f"v{i}", "name": f"Longname{i} Holt", "family": "holt"} for i in range(40)]
    given = answer(order([v["id"] for v in many[:39]]))
    assert "too much for one command" in refusal(given, command(villagers=many))


@pytest.mark.parametrize(
    "given",
    [
        order(["nobody"]),
        order([]),
        order(action="dance"),
        build(target="castle"),
        build(near="moon"),
        order(action="build", target="storehouse"),
        order() | {"near": "well"},
        order(target="moon"),
        order(target=None),
        order(action="go_home", target="well"),
        order(action="carry_on", target=None, until={"amount": 1, "unit": "hours"}),
        order(until={"day": "today", "time": "25:00"}),
        order(until={"amount": 0, "unit": "days"}),
    ],
)
def test_the_model_can_only_answer_from_the_command(given):
    assert refusal(answer(given)).startswith("I couldn't work that out")


def test_a_command_for_some_villagers_stays_with_them():
    body = command(scope={"villagers": ["mira", "ana"]})
    summary, orders = plan(answer(order()), body)
    assert summary == "Mira and Ana walk to the well"
    assert orders[0]["scope"] == {"villagers": ["mira", "ana"]}
    assert refusal(answer(order(["tom"])), body).startswith("I couldn't work that out")


def test_villagers_who_share_a_first_name_get_their_full_name():
    twins = [*VILLAGERS, {"id": "ana2", "name": "Ana Fenn", "family": "fenn"}]
    assert plan(answer(order(["ana", "tom"])), command(villagers=twins))[0] == "Tom and Ana Reed walk to the well"


def test_an_order_without_its_own_wording_is_read_back_by_its_label():
    menu = [{"id": "pray", "hint": "Pray."}, {"id": "clean", "hint": "Clean a place.", "targets": PLACES}]
    orders = {"clean": Order("Clean up", True)}
    given = answer(
        order(["ana"], "clean", "well", {"amount": 1, "unit": "hours"}),
        order(["tom"], "pray", None),
    )
    assert plan(given, command(menu=menu), orders=orders)[0] == "Ana: Clean up, the well until 08:00. Tom: pray"


def test_the_wording_comes_from_the_orders_content():
    wording = {"many": "dance around {target}", "one": "dances around {target} {alone}"}
    orders = {"go_to": Order("Dance", True, wording)}
    assert plan(answer(order(["ana", "tom"])), orders=orders)[0] == "Tom and Ana dance around the well"
    assert plan(answer(order(["ana"])), orders=orders)[0] == "Ana dances around the well {alone}"
    timed = order(["ana"], until={"amount": 1, "unit": "hours"})
    assert plan(answer(timed), orders=orders)[0] == "Ana: Dance, the well until 08:00", "no wording for a timed one"


def test_the_prompt_holds_what_the_model_needs():
    prompt = Interpreter(FakeLLM([]), ORDERS, START_MINUTE).build_prompt(command("wait $here {now}"), SEVEN)
    for text in [
        "- The holt family: mira (Mira Holt), tom (Tom Holt)",
        "- go_to: Walk to a place.",
        "  - target food_store: Food store",
        "  - target storehouse: storehouse",
        "  - near one of: well, food_store, holt_house",
        "It is 07:00.",
        "wait $here {now}",
    ]:
        assert text in prompt, text


def run(scenario, script, limit=20):
    """Runs `scenario(commands, queue, clock)` and returns what was sent to the sim."""
    sent = []

    async def send(message_type, body):
        envelope = {"v": 1, "type": message_type, "id": "brain-1", "tick": 0, "body": body}
        messages.check(envelope, messages.FROM_BRAIN)
        sent.append((message_type, body))
        return True

    async def go():
        now = [1000.0]
        queue = ThoughtQueue(FakeLLM(script), lambda response: send("action_response", response), limit, lambda: now[0])
        interpreter = Interpreter(queue._llm, ORDERS, START_MINUTE)
        commands = Commands(interpreter, queue, send, lambda: now[0])
        thinking = asyncio.create_task(queue.run())
        await scenario(commands, queue, now)
        thinking.cancel()

    asyncio.run(go())
    return sent


async def settle():
    for _ in range(20):
        await asyncio.sleep(0)


async def give(commands, command_id="cmd-1"):
    await commands.on_command(command(command_id=command_id), SEVEN)


def confirm(yes=True, command_id="cmd-1") -> dict:
    return {"command_id": command_id, "confirmed": yes}


def test_confirming_sends_exactly_the_planned_orders_once():
    async def scenario(commands, queue, now):
        await give(commands)
        await settle()
        now[0] += PLAN_LIFE_SECONDS
        await commands.on_confirm(confirm())
        await commands.on_confirm(confirm())

    sent = run(scenario, [answer(order(["ana"], until={"amount": 1, "unit": "hours"}))])
    assert [t for t, _ in sent] == ["command_plan", "god_orders", "command_plan"]
    assert sent[1][1] == {"command_id": "cmd-1", "orders": sent[0][1]["orders"]}
    assert sent[2][1] == {"re": "cmd-1", "summary": TOO_OLD, "orders": []}


def test_a_cancelled_plan_is_gone():
    async def scenario(commands, queue, now):
        await give(commands)
        await settle()
        await commands.on_confirm(confirm(False))
        assert commands._plans == {}

    assert [t for t, _ in run(scenario, [answer(order())])] == ["command_plan"]


def test_a_plan_that_got_too_old_is_not_carried_out():
    async def scenario(commands, queue, now):
        await give(commands)
        await settle()
        now[0] += PLAN_LIFE_SECONDS + 1
        await commands.on_confirm(confirm())

    sent = run(scenario, [answer(order())])
    assert sent[1:] == [("command_plan", {"re": "cmd-1", "summary": TOO_OLD, "orders": []})]


def test_an_impossible_command_and_a_broken_model_give_plans_without_orders():
    async def scenario(commands, queue, now):
        await give(commands, "a")
        await give(commands, "b")
        await settle()
        window = queue.stats.report()["1"]
        assert (window["done"], window["failed"]) == (1, 1)

    sent = run(scenario, [answer(cannot="nobody can fly"), Failure("down")])
    assert [body["orders"] for _, body in sent] == [[], []]
    assert sent[0][1]["summary"] == "I can't do that yet: nobody can fly"


def test_a_bug_in_planning_is_reported_and_the_queue_goes_on():
    def script(m, s):
        if "boom" in m[0]["content"]:
            raise RuntimeError("oops")
        return answer(order())

    async def scenario(commands, queue, now):
        await commands.on_command(command("boom", command_id="a"), SEVEN)
        await give(commands, "b")
        await settle()

    sent = run(scenario, script)
    assert [(b["re"], len(b["orders"])) for _, b in sent] == [("a", 0), ("b", 1)]


def test_commands_go_before_villager_thoughts():
    request = json.loads((EXAMPLES / "thought_request.json").read_text())["body"]
    idle = {"action": "idle", "target": None, "reason": "Rain."}

    async def scenario(commands, queue, now):
        await queue.add(request)
        await give(commands)
        await settle()

    script = lambda m, s: answer(order()) if "orders" in s.get("properties", {}) else idle  # noqa: E731
    assert [t for t, _ in run(scenario, script)] == ["command_plan", "action_response"]


def test_too_many_commands_at_once():
    async def scenario(commands, queue, now):
        await give(commands, "a")
        await give(commands, "b")
        await settle()

    sent = run(scenario, [answer(order())], limit=1)
    assert [(b["re"], b["summary"]) for _, b in sent] == [("a", TOO_BUSY), ("b", "All 4 villagers walk to the well")]


def test_the_whole_way_over_the_socket():
    llm = FakeLLM([answer(order())])
    with TestClient(create_app(Config(), llm)) as client, client.websocket_connect("/v1/sim") as sim:
        sim.send_json(json.loads((EXAMPLES / "hello.json").read_text()))
        sim.send_json({"v": 1, "type": "god_command", "id": "sim-2", "tick": 120, "body": command("to the well")})
        made = sim.receive_json()
        assert (made["type"], made["body"]["re"]) == ("command_plan", "cmd-1")
        assert "It is 08:00." in llm.asked[0].messages[0]["content"]
        sim.send_json({"v": 1, "type": "command_confirm", "id": "sim-3", "tick": 121, "body": confirm()})
        orders = sim.receive_json()
        assert (orders["type"], orders["body"]["orders"]) == ("god_orders", made["body"]["orders"])


POWERS = [
    {"id": "gift_wood", "label": "Gift of wood", "line": "Leaves logs at a spot.", "needs": "spot"}
    | {"dangerous": False, "count": 40, "targets": PLACES},
    {"id": "heal", "label": "Heal", "line": "Someone sick gets well.", "needs": "villager", "dangerous": False},
    {"id": "dream", "label": "Send a dream", "line": "Someone dreams it.", "needs": "villager"}
    | {"dangerous": False, "asks": ["text"]},
    {"id": "omen", "label": "Lights in the sky", "line": "Everyone sees them.", "needs": "nothing"}
    | {"dangerous": False, "asks": ["hour"]},
    {
        "id": "strike",
        "label": "Strike down",
        "line": "They die. Only as the last step.",
        "needs": "villager",
        "dangerous": True,
    },
]


def plan_powers(*powers, orders=(), body=None):
    interpreter = Interpreter(FakeLLM([answer(*orders) | {"powers": list(powers)}]), ORDERS, START_MINUTE)
    summary, planned, used = asyncio.run(interpreter.plan((body or command()) | {"powers": POWERS}, SEVEN))
    message = {"re": "cmd-1", "summary": summary, "orders": planned, "powers": used}
    messages.check({"v": 1, "type": "command_plan", "id": "b", "tick": 0, "body": message}, messages.FROM_BRAIN)
    return summary, planned, used


def test_powers_are_read_back_in_the_words_of_their_content():
    who = command()["villagers"][0]
    name = who["name"].split()[0]
    for power, said, sent in [
        ({"power": "gift_wood", "target": "well", "count": 60}, "Gift of wood by the well, 60", None),
        ({"power": "gift_wood", "target": "holt_house", "count": None}, "Gift of wood by the Holt house, 40", "count"),
        ({"power": "heal", "target": who["id"]}, f"Heal: {name}", None),
        ({"power": "dream", "target": who["id"], "text": "a  boat"}, f'Send a dream: {name}, "a boat"', None),
        ({"power": "omen", "target": None, "hour": 21}, "Lights in the sky at 21:00", "target"),
        ({"power": "strike", "target": who["id"]}, f"Strike down: {name}. They die, and nothing can undo it", None),
    ]:
        summary, orders, powers = plan_powers(power)
        assert (summary, orders) == (said, [])
        assert powers == [{k: v for k, v in power.items() if k != sent}]


def test_one_command_can_have_orders_and_powers():
    gift = {"power": "gift_wood", "target": "well", "count": None}
    summary, orders, powers = plan_powers(gift, orders=[order()])
    assert summary.endswith("Gift of wood by the well, 40") and len(orders) == len(powers) == 1


def test_the_model_can_only_pick_powers_that_there_are():
    schema = Interpreter(FakeLLM([]), ORDERS, START_MINUTE).answer_schema(command() | {"powers": POWERS})
    for bad in [
        {"power": "flood", "target": None},
        {"power": "heal", "target": "well"},
        {"power": "heal", "target": "nobody"},
        {"power": "gift_wood", "target": "moon", "count": 1},
        {"power": "strike", "target": None},
    ]:
        assert isinstance(check_answer(json.dumps(answer() | {"powers": [bad]}), schema), Failure), bad


def test_a_sim_without_powers_gets_the_prompt_and_the_answers_as_before():
    interpreter = Interpreter(FakeLLM([]), ORDERS, START_MINUTE)
    assert "powers" not in interpreter.answer_schema(command())["properties"]
    assert "What the god does himself" not in interpreter.build_prompt(command(), SEVEN)
    prompt = interpreter.build_prompt(command() | {"powers": POWERS}, SEVEN)
    assert "- gift_wood: Gift of wood. Leaves logs at a spot. target: a place's id; count: usually 40" in prompt
    assert "- everything that's done beside a place: well, food_store, holt_house" in prompt and "$" not in prompt


def test_what_every_command_begins_with_is_read_ahead():
    heard = []

    class Reads(FakeLLM):
        async def read_ahead(self, beginning):
            heard.append(beginning)
            return True

    interpreter = Interpreter(Reads([]), ORDERS, START_MINUTE)
    powers = content.load_powers()
    assert asyncio.run(interpreter.warm_up(powers)) == "ok"
    field = {"id": "bless_field", "label": "Bless", "line": "x", "needs": "place", "dangerous": False}
    now = [power | {"targets": PLACES} for power in powers if power["needs"] != "place"]
    for there in (now, [field | {"targets": PLACES}, *now]):
        prompt = interpreter.build_prompt(command("go", powers=there), SEVEN)
        shared = len(heard[0]) - len(heard[0].split("- bless_building")[-1]) - len("- bless_building")
        assert prompt[:shared] == heard[0][:shared], "the ones that aren't always there come last"
        assert shared > 0.9 * len(heard[0])


def test_a_command_has_the_longer_time():
    """A cold first command takes a minute with the real model, which is where the brain would give up (#772)."""
    waited = []

    class Slow(FakeLLM):
        async def ask(self, messages, schema, max_tokens=320, can_wait=False):
            waited.append(can_wait)
            return await super().ask(messages, schema, max_tokens, can_wait)

    asyncio.run(Interpreter(Slow([answer(order())]), ORDERS, START_MINUTE).plan(command(), SEVEN))
    assert waited == [True]


def test_the_prompt_tells_apart_what_was_mixed_up():
    """Four typed commands went wrong with the real model (#772). CI can only see that the hints are there."""
    powers = [power | {"targets": PLACES} for power in content.load_powers()]
    prompt = Interpreter(FakeLLM([]), ORDERS, START_MINUTE).build_prompt(command() | {"powers": powers}, SEVEN)
    for hint in [
        'Get, fetch, pick, chop and "go fishing" are the order "gather"',
        '"Tom, get 2 loads of wood" are only an order',
        "Planting trees and stopping the rain are powers",
        "Stops the rain",
        "Only for a storm",
        "Plants trees",
    ]:
        assert hint in prompt, hint


def test_the_powers_are_those_the_sim_sends():
    ids = {power["id"]: power for power in content.load_powers()}
    assert ids["gift_wood"]["count"] == 40 and ids["dream"]["asks"] == ["text"] and ids["strike"]["dangerous"]


def test_it_is_read_ahead_when_a_sim_connects_and_nothing_else_waits():
    order = []
    queue = ThoughtQueue(FakeLLM([]), None)

    async def work(name):
        order.append(name)
        return "ok"

    async def run():
        queue.put_when_idle(lambda: work("read ahead"))
        await queue.put("idea", lambda: work("idea"), None)
        await queue.put("command", lambda: work("command"), None)
        running = asyncio.create_task(queue.run())
        while len(order) < 3:
            await asyncio.sleep(0)
        await asyncio.sleep(0)
        running.cancel()

    asyncio.run(run())
    assert order == ["command", "idea", "read ahead"]
    assert queue.stats.report()["1"]["done"] == 2, "it's nobody's thought"
