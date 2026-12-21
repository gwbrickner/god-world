"""One villager thought: the prompt, what the model may answer, and the response.

Everything comes from the thought_request. The brain keeps no world state.
"""

from collections.abc import Callable, Mapping
from pathlib import Path
from string import Template

from godworld_brain.llm import LLM, Failure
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

# Shorter than a line, because the sim puts who talked and where in front of it.
MAX_SUMMARY = 100

# From this score up (-1 to 1), the best first.
FEELINGS = (
    (0.6, "are close friends"),
    (0.2, "like each other"),
    (-0.2, "have no strong feelings about each other"),
    (-0.6, "don't like each other"),
)

LINE = {"type": "string", "minLength": 1, "maxLength": MAX_LINE}

Recall = Callable[[str], list[str]]


def no_memories(villager_id: str) -> list[str]:
    return []


async def think(request: dict, llm: LLM, thought_log: ThoughtLog | None = None, recall: Recall = no_memories) -> dict:
    """The action_response to a request. Costs one model call, which goes in the log.

    `recall` gives a villager's memories for the prompt.
    """
    memories = {}
    if request["trigger"]["kind"] == "meeting":
        everyone = [request["villager"], *request.get("others", [])]
        memories = {villager["id"]: recall(villager["id"]) for villager in everyone}
    messages = [{"role": "user", "content": build_prompt(request, memories)}]
    reply = await llm.ask(messages, answer_schema(request))
    if thought_log is not None:
        thought_log.write(request, messages, reply, memories)
    if isinstance(reply.answer, Failure):
        return failed(request, reply.answer.reason)
    return _response(request, "ok") | reply.answer


def dropped(request: dict) -> dict:
    return _response(request, "dropped")


def failed(request: dict, reason: str) -> dict:
    return _response(request, "failed") | {"error": " ".join(reason.split())[:MAX_LINE] or "unknown"}


def answer_schema(request: dict) -> dict:
    """Allows only the menu's actions, each with one of its own targets."""
    options = []
    for entry in request["menu"]:
        targets = [t["id"] for t in entry.get("targets", [])]
        fields = {
            "action": {"const": entry["id"]},
            "target": {"enum": targets} if targets else {"type": "null"},
            "reason": LINE,
        }
        if request["trigger"]["kind"] == "command":
            options.append(_object(fields | {"response": {"enum": ["comply", "comply_grudgingly", "refuse"]}}))
            options.append(_object(fields | {"response": {"const": "negotiate"}, "counter_offer": LINE}))
        elif request["trigger"]["kind"] == "meeting":
            summary = LINE | {"maxLength": MAX_SUMMARY}
            options.append(_object(fields | {"summary": summary, "tone": {"enum": ["warm", "neutral", "tense"]}}))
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
        needs="\n".join(f"- {name} {value:.0f}" for name, value in villager["needs"].items()),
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


def _object(fields: dict) -> dict:
    return {"type": "object", "additionalProperties": False, "required": list(fields), "properties": fields}


def _extra_rules(request: dict) -> str:
    kind = request["trigger"]["kind"]
    if kind == "command":
        return COMMAND_RULES
    if kind == "meeting":
        partners = " and ".join(other["name"] for other in request.get("others", []))
        return Template(MEETING_RULES).substitute(name=request["villager"]["name"], partner=partners or "the other")
    return ""


def _people(request: dict, memories: Mapping[str, list[str]]) -> str:
    """What the villager remembers, and who they've met. What both remember is only told once."""
    if request["trigger"]["kind"] != "meeting":
        return ""
    villager = request["villager"]
    text = _memory_section(villager["name"], memories.get(villager["id"], []))
    for other in request.get("others", []):
        text += f"\n## {other['name']}\n\n- Traits: {_numbers(other['traits'])}\n"
        text += f"- {villager['name']} and {other['name']} {_feeling(other['relationship'])}.\n"
        shared = memories.get(villager["id"], [])
        text += _memory_section(other["name"], [m for m in memories.get(other["id"], []) if m not in shared])
    return text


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
