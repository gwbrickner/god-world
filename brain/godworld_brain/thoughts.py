"""One villager thought: the prompt, what the model may answer, and the response.

Everything comes from the thought_request. The brain keeps no world state.
"""

from collections.abc import Mapping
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

LINE = {"type": "string", "minLength": 1, "maxLength": MAX_LINE}


async def think(request: dict, llm: LLM, thought_log: ThoughtLog | None = None) -> dict:
    """The action_response to a request. Costs one model call, which goes in the log."""
    messages = [{"role": "user", "content": build_prompt(request)}]
    reply = await llm.ask(messages, answer_schema(request))
    if thought_log is not None:
        thought_log.write(request, messages, reply)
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
        else:
            options.append(_object(fields))
    return {"anyOf": options}


def build_prompt(request: dict) -> str:
    """Starts with what every thought shares, so that llama.cpp can reuse it (see brain/README.md)."""
    villager = request["villager"]
    situation = request["situation"]
    is_command = request["trigger"]["kind"] == "command"
    return TEMPLATE.substitute(
        extra_rules=COMMAND_RULES if is_command else "",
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
        menu="\n".join(_menu_lines(request["menu"])),
    )


def _response(request: dict, status: str) -> dict:
    return {"re": request["request_id"], "villager_id": request["villager"]["id"], "status": status}


def _object(fields: dict) -> dict:
    return {"type": "object", "additionalProperties": False, "required": list(fields), "properties": fields}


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
