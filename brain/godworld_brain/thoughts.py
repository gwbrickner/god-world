"""One villager thought: the prompt, what the model may answer, and the response.

Everything comes from the thought_request. The brain keeps no world state.
"""

from collections.abc import Callable, Mapping
from pathlib import Path
from string import Template

from godworld_brain.llm import LLM, Failure, check_answer
from godworld_brain.thought_log import ThoughtLog

MAX_LINE = 160

TEMPLATE = Template((Path(__file__).parent / "thought_prompt.txt").read_text())

TRIGGERS = {
    "command": "the god gave you an order",
    "emergency": "an emergency",
    "event": "something big happened",
    "morning_plan": "you are planning your day",
    "meeting": "you met someone",
    "evening_reflection": "you are looking back on the day",
}

COMMAND_RULES = """
## Extra fields

- "response": "<comply, comply_grudgingly, negotiate or refuse>", which is how you take the god's order.
- "counter_offer": "<one short sentence saying what you want in return>", only if the response is "negotiate".
"""

MEETING_RULES = """
## Extra fields

- "summary": "<what one of them told or asked the other, as gossip in the past tense, at most 100 characters>".
  Name one concrete thing: something they remember, or how hungry, tired or lonely one of them is.
  Start with a first name. Don't say that they talked or where, and don't make up events.
- "tone": "<warm, neutral or tense>", which is how $name and $partner got along this time.
  Friends are mostly warm. Rivals are mostly tense: they complain, blame or mock.
"""

PLAN_RULES = """
## Extra fields

- "then": [{"action": "<action id>", "target": <target id or null>}, ...], up to two more things to do today after the
  first one, each from the menu and all different. Leave it out if one is enough.

This is a plan for the villager's free time. Work, meals and sleep happen anyway. Think of who they like or avoid, and
what they remember.
"""

# How many goals can follow a plan's first one.
MAX_THEN = 2

# Shorter than a line, because the sim puts who talked and where in front of it.
MAX_SUMMARY = 100

# From this score up (-1 to 1), the best first.
FEELINGS = (
    (0.6, "are close friends"),
    (0.2, "like each other"),
    (-0.2, "have no strong feelings about each other"),
    (-0.6, "don't like each other"),
)

# The same for needs, from 0 to 100.
NEED_WORDS = ((50, "fine"), (25, "a problem"), (0, "urgent"))

LINE = {"type": "string", "minLength": 1, "maxLength": MAX_LINE}

Recall = Callable[[str, str], list[str]]  # of a villager id, for a trigger kind


def no_memories(villager_id: str, kind: str) -> list[str]:
    return []


async def think(request: dict, llm: LLM, thought_log: ThoughtLog | None = None, recall: Recall = no_memories) -> dict:
    """The action_response to a request. Costs one model call, which goes in the log.

    `recall` gives a villager's memories for the prompt.
    """
    kind = request["trigger"]["kind"]
    everyone = []
    if kind == "meeting":
        everyone = [request["villager"], *request.get("others", [])]
    elif kind == "morning_plan":
        everyone = [request["villager"]]
    memories = {villager["id"]: recall(villager["id"], kind) for villager in everyone}
    messages = [{"role": "user", "content": build_prompt(request, memories)}]
    reply = await llm.ask(messages, answer_schema(request))
    if thought_log is not None:
        thought_log.write(request, messages, reply, memories)
    answer = reply.answer
    if kind == "morning_plan" and isinstance(answer, Failure) and reply.raw is not None:
        answer = _what_is_left_of_plan(request, reply.raw, answer)
    if isinstance(answer, Failure):
        return failed(request, answer.reason)
    return _response(request, "ok") | answer


def dropped(request: dict) -> dict:
    return _response(request, "dropped")


def failed(request: dict, reason: str) -> dict:
    return _response(request, "failed") | {"error": " ".join(reason.split())[:MAX_LINE] or "unknown"}


def _what_is_left_of_plan(request: dict, raw: str, failure: Failure) -> dict | Failure:
    """The plan without the goals that aren't on the menu. llama.cpp can't write those, but another server may."""
    goal = {"action": {"type": "string"}, "target": {"type": ["string", "null"]}}
    then = {"type": "array", "maxItems": MAX_THEN, "items": _object(goal)}
    plan = check_answer(raw, _object(goal | {"reason": LINE}, {"then": then}))
    if isinstance(plan, Failure):
        return failure
    goals = [{"action": plan["action"], "target": plan["target"]}, *plan.get("then", [])]
    allowed = [(entry["id"], target) for entry in request["menu"] for target in _target_ids(entry) or [None]]
    left = [goal for goal in goals if (goal["action"], goal["target"]) in allowed]
    if not left:
        return failure
    return left[0] | {"reason": plan["reason"]} | ({"then": left[1:]} if left[1:] else {})


def answer_schema(request: dict) -> dict:
    """Allows only the menu's actions, each with one of its own targets."""
    options = []
    choices = [_choice(entry) for entry in request["menu"]]
    for choice in choices:
        fields = choice | {"reason": LINE}
        if request["trigger"]["kind"] == "command":
            options.append(_object(fields | {"response": {"enum": ["comply", "comply_grudgingly", "refuse"]}}))
            options.append(_object(fields | {"response": {"const": "negotiate"}, "counter_offer": LINE}))
        elif request["trigger"]["kind"] == "meeting":
            summary = LINE | {"maxLength": MAX_SUMMARY}
            options.append(_object(fields | {"summary": summary, "tone": {"enum": ["warm", "neutral", "tense"]}}))
        elif request["trigger"]["kind"] == "morning_plan":
            goal = {"anyOf": [_object(other) for other in choices]}
            then = {"type": "array", "minItems": 1, "maxItems": MAX_THEN, "items": goal}
            options.append(_object(fields, {"then": then}))
        else:
            options.append(_object(fields))
    return {"anyOf": options}


def build_prompt(request: dict, memories: Mapping[str, list[str]] | None = None) -> str:
    """Starts with what every thought shares, so that llama.cpp can reuse it (see brain/README.md).

    `memories` are those of everyone it's about, by villager id.
    """
    villager = request["villager"]
    situation = request["situation"]
    return TEMPLATE.substitute(
        extra_rules=_extra_rules(request),
        name=villager["name"],
        age=villager["age"],
        life_stage=villager["life_stage"],
        traits=_numbers(villager["traits"]),
        skills=_numbers(villager["skills"]),
        trust=f"{villager['trust']:.2f}",
        fear=f"{villager['fear']:.2f}",
        needs=_needs_in_words(villager["needs"]),
        time_text=situation["time_text"],
        weather=f"- Weather: {situation['weather']}\n" if "weather" in situation else "",
        place=villager["place"],
        activity=villager["activity"],
        stores=_numbers(situation["stores"]),
        trigger=_trigger_text(request["trigger"]),
        people=_people(request, memories or {}),
        menu="\n".join(_menu_lines(request["menu"])),
    )


def _response(request: dict, status: str) -> dict:
    return {"re": request["request_id"], "villager_id": request["villager"]["id"], "status": status}


def _target_ids(entry: dict) -> list[str]:
    return [target["id"] for target in entry.get("targets", [])]


def _choice(entry: dict) -> dict:
    targets = _target_ids(entry)
    return {"action": {"const": entry["id"]}, "target": {"enum": targets} if targets else {"type": "null"}}


def _object(fields: dict, optional: dict | None = None) -> dict:
    properties = fields | (optional or {})
    return {"type": "object", "additionalProperties": False, "required": list(fields), "properties": properties}


def _extra_rules(request: dict) -> str:
    kind = request["trigger"]["kind"]
    if kind == "command":
        return COMMAND_RULES
    if kind == "morning_plan":
        return PLAN_RULES
    if kind == "meeting":
        partners = " and ".join(other["name"] for other in request.get("others", []))
        return Template(MEETING_RULES).substitute(name=request["villager"]["name"], partner=partners or "the other")
    return ""


def _people(request: dict, memories: Mapping[str, list[str]]) -> str:
    """What the villager remembers, and who it's about. What both in a talk remember is only told once."""
    kind = request["trigger"]["kind"]
    if kind not in ("meeting", "morning_plan"):
        return ""
    villager = request["villager"]
    text = _memory_section(villager["name"], memories.get(villager["id"], []))
    if kind == "morning_plan":
        others = [f"- {o['name']}: they {_feeling(o['relationship'])}\n" for o in request.get("others", [])]
        return text + (f"\n## How {villager['name']} gets along with others\n\n" + "".join(others) if others else "")
    for other in request.get("others", []):
        text += f"\n## {other['name']}\n\n- Traits: {_numbers(other['traits'])}\n"
        if "needs" in other:
            text += f"- Needs: {_needs_in_words(other['needs'])}\n"
        text += f"- {villager['name']} and {other['name']} {_feeling(other['relationship'])}.\n"
        shared = memories.get(villager["id"], [])
        text += _memory_section(other["name"], [m for m in memories.get(other["id"], []) if m not in shared])
    return text


def _needs_in_words(needs: Mapping[str, float]) -> str:
    """For example "hunger fine, rest a problem". As a number, the model took a hunger of 100 for very hungry."""
    return ", ".join(
        f"{name} {next(words for least, words in NEED_WORDS if value >= least)}" for name, value in needs.items()
    )


def _feeling(score: float) -> str:
    """In words, because the model hardly reacted to the number. The steps are placeholders."""
    for least, words in FEELINGS:
        if score >= least:
            return words
    return "are rivals and can't stand each other"


def _memory_section(name: str, memories: list[str]) -> str:
    if not memories:
        return ""
    return f"\n## What {name} remembers, newest first\n\n" + "".join(f"- {memory}\n" for memory in memories)


def _trigger_text(trigger: dict) -> str:
    text = TRIGGERS[trigger["kind"]]
    if "order" in trigger:
        order = trigger["order"]
        text += f" ({order['action']}" + (f", target {order['target']})" if order["target"] else ")")
    if "detail" in trigger:
        text += f": {trigger['detail']}"
    return text


def _menu_lines(menu: list[dict]) -> list[str]:
    lines = []
    for entry in menu:
        lines.append(f"- {entry['id']}: {entry['hint']}")
        lines += [f"  - target {target['id']}: {target['label']}" for target in entry.get("targets", [])]
    return lines


def _numbers(values: Mapping[str, float]) -> str:
    return ", ".join(f"{name} {round(value, 2):g}" for name, value in values.items()) or "none"
