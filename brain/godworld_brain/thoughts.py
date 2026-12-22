"""One villager thought: the prompt, what the model may answer, and the response.

Everything comes from the thought_request. The brain keeps no world state.
"""

from collections.abc import Mapping
from pathlib import Path
from string import Template

from godworld_brain import content, talks
from godworld_brain.llm import LLM, MAX_TOKENS, Failure, check_answer
from godworld_brain.minds import NO_MINDS, Minds
from godworld_brain.thought_log import ThoughtLog

MAX_LINE = 160

# How villagers talk to the god, in every prompt where their words can reach him. Never as a prayer.
TO_THE_GOD = (Path(__file__).parent / "to_the_god.txt").read_text().strip()


def _template(name: str) -> Template:
    """That line goes in right away, so that all prompts of a kind still start with the same text."""
    return Template((Path(__file__).parent / name).read_text().replace("$to_the_god", TO_THE_GOD))


TEMPLATE = _template("thought_prompt.txt")

# A scholar has nothing to pick from a menu, so an idea has a prompt of its own.
IDEA_TEMPLATE = _template("idea_prompt.txt")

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

- "response": "<comply, comply_grudgingly or refuse>", which is how the villager takes the god's order. Put it
  right before "reason", which has to fit it. The menu only has what the god ordered: name it even if they refuse.
  - comply: the order is reasonable, or they trust the god deeply.
  - comply_grudgingly: it costs them something, and they only do it because they fear the god or trust it enough.
  - refuse: it's unfair or asks too much, and they don't fear the god much. Villagers do say no to their god.

$name $trust, and $name $fear.
"""

MEETING_RULES = """
## Extra fields

- "summary": "<what was said, retold by a neighbor in the past tense, at most 100 characters>". This time $way
  $topic. Say what exactly they said, such as "Ana asked Tom to help mend her roof before the rain" or "Tom grumbled
  that the forest is too far for his old boots". Start with a first name. A small detail may be made up, but no
  events. Don't say that they talked, met or where.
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

LEAVE_OUT_THEN = "Leave it out if one is enough."
EMPTY_THEN = "Empty ([]) if one is enough."

# Follows PLAN_RULES when the villager may ask for a building, or back a request that's on the board (decisions 0031 and
# 0036). Both extra fields are always there then,
# empty or null if need be: a field that may be left out is one the model never adds (#229).
PROPOSE_RULES = """
Villagers can't put up a building by themselves, but they can ask the god for one. Nothing is built unless the god
says yes, and asking takes none of their time.
$needs
Always add this as the last field. It's their request if one of these matters to them, and null if none does:

$forms$offered"""

ASK_FORM = """\
- "propose": {"building": "<building id>", "near": <a place id from below, or null>, "reason": "<one short sentence to
  the god in the villager's own voice: why the village needs it>"}
"""

ASK_OFFER = """
What can be asked for:

$buildings
- near one of: $near
"""

# One field for both, so there's one choice to make. The answer to the sim has `back` instead.
BACK_FORM = """\
- "propose": {"request_id": "<request id>"} to agree with a request that others already made
"""

# How many goals can follow a plan's first one.
MAX_THEN = 2

REFLECTION_RULES = """
## Extra fields

- "reflection": "<two or three short sentences in the villager's own voice, looking back on today>".
  Say what mattered most, how it made them feel, and what they want to do about it. Don't list everything, and don't
  make up events. If hardly anything happened, say how such a quiet day felt.
"""

MAX_REFLECTION = 600

# Shorter than a line, because the sim puts who talked and where in front of it.
MAX_SUMMARY = 100

# As in the action_response schema.
MAX_IDEA_TITLE = 60

# How the sim lists what's on the request board, in an idea's `known`.
ON_THE_BOARD = "on the board: "

# From this score up (-1 to 1), the best first.
FEELINGS = (
    (0.6, "are close friends"),
    (0.2, "like each other"),
    (-0.2, "have no strong feelings about each other"),
    (-0.6, "don't like each other"),
)

# How a villager feels about the god from this score up (0 to 1), in words for the same reason. Placeholders too.
TRUST = ((0.8, "trusts the god deeply"), (0.6, "trusts the god"), (0.4, "trusts the god a little, but has doubts"))
NO_TRUST = "doesn't trust the god"
FEAR = ((0.7, "is terrified of the god's punishment"), (0.4, "is afraid of the god's punishment"))
NO_FEAR = "isn't afraid of being punished"

LINE = {"type": "string", "minLength": 1, "maxLength": MAX_LINE}


async def think(request: dict, llm: LLM, thought_log: ThoughtLog | None = None, minds: Minds = NO_MINDS) -> dict:
    """The action_response to a request. Costs one model call, which goes in the log.

    A reflection is kept in `minds`, and never sent.
    """
    kind = request["trigger"]["kind"]
    everyone = []
    if kind in ("morning_plan", "evening_reflection", "idea"):
        everyone = [request["villager"]]
    factor = content.load_deep_factor() if request.get("depth") == "deep" else 1
    memories = {villager["id"]: minds.memories(villager["id"], kind, factor) for villager in everyone}
    to_tell = talks.to_tell(request, minds) if kind == "meeting" else {}
    if kind == "meeting":
        memories = {villager_id: [talks.as_told(m.text) for m in told] for villager_id, told in to_tell.items()}
        # A replay of the log has its topic already.
        request = {"topic": talks.topic(request, to_tell, minds)} | request
    reflection = minds.reflection(request["villager"]["id"])
    messages = [{"role": "user", "content": build_prompt(request, memories, reflection)}]
    reply = await llm.ask(messages, answer_schema(request), MAX_TOKENS * factor)
    if thought_log is not None:
        thought_log.write(request, messages, reply, memories, reflection)
    answer = reply.answer
    if kind == "morning_plan" and isinstance(answer, Failure) and reply.raw is not None:
        answer = _what_is_left_of_plan(request, reply.raw, answer)
    if isinstance(answer, Failure):
        return failed(request, answer.reason)
    if kind == "evening_reflection":
        text = " ".join(answer["reflection"].split())
        if not text:
            return failed(request, "the reflection is empty")
        minds.keep_reflection(request["villager"]["id"], text)
        answer = {name: value for name, value in answer.items() if name != "reflection"}
    if kind == "morning_plan":
        answer = {name: value for name, value in answer.items() if value or name not in ("then", "propose")}
        if "request_id" in answer.get("propose", {}):
            answer["back"] = answer.pop("propose")
    if kind == "meeting":
        talks.keep_told(request, to_tell, minds)
    minds.keep_thought(request["villager"]["id"], answer["reason"])
    return _response(request, "ok") | answer


def dropped(request: dict) -> dict:
    return _response(request, "dropped")


def failed(request: dict, reason: str) -> dict:
    return _response(request, "failed") | {"error": " ".join(reason.split())[:MAX_LINE] or "unknown"}


def _what_is_left_of_plan(request: dict, raw: str, failure: Failure) -> dict | Failure:
    """The plan without the goals that aren't on the menu. llama.cpp can't write those, but another server may."""
    goal = {"action": {"type": "string"}, "target": {"type": ["string", "null"]}}
    then = {"type": "array", "maxItems": MAX_THEN, "items": _object(goal)}
    plan = check_answer(raw, _object(goal | {"reason": LINE}, {"then": then} | _propose_choice(request)))
    if isinstance(plan, Failure):
        return failure
    goals = [{"action": plan["action"], "target": plan["target"]}, *plan.get("then", [])]
    allowed = [(entry["id"], target) for entry in request["menu"] for target in _target_ids(entry) or [None]]
    left = [goal for goal in goals if (goal["action"], goal["target"]) in allowed]
    if not left:
        return failure
    propose = {"propose": plan["propose"]} if plan.get("propose") else {}
    return left[0] | {"reason": plan["reason"]} | ({"then": left[1:]} if left[1:] else {}) | propose


def answer_schema(request: dict) -> dict:
    """Allows only the menu's actions, each with one of its own targets. An idea has no action."""
    if request["trigger"]["kind"] == "idea":
        idea = _object({"title": LINE | {"maxLength": MAX_IDEA_TITLE}, "reason": LINE})
        # What they noticed comes first, so that the idea follows from it.
        return _object({"reason": LINE, "idea": {"anyOf": [idea, {"type": "null"}]}})
    options = []
    choices = [_choice(entry) for entry in request["menu"]]
    for choice in choices:
        fields = choice | {"reason": LINE}
        if request["trigger"]["kind"] == "command":
            # Decided before the reason: otherwise a refusal could say "I'll do it".
            response = {"enum": ["comply", "comply_grudgingly", "refuse"]}
            options.append(_object(choice | {"response": response, "reason": LINE}))
        elif request["trigger"]["kind"] == "meeting":
            summary = LINE | {"maxLength": MAX_SUMMARY}
            options.append(_object(fields | {"summary": summary, "tone": {"enum": ["warm", "neutral", "tense"]}}))
        elif request["trigger"]["kind"] == "evening_reflection":
            options.append(_object(fields | {"reflection": LINE | {"maxLength": MAX_REFLECTION}}))
        elif request["trigger"]["kind"] == "morning_plan":
            goal = {"anyOf": [_object(other) for other in choices]}
            then = {"type": "array", "maxItems": MAX_THEN, "items": goal}
            if "proposals" in request:
                options.append(_object(fields | {"then": then} | _propose_choice(request)))
            else:
                options.append(_object(fields, {"then": then | {"minItems": 1}}))
        else:
            options.append(_object(fields))
    return {"anyOf": options}


def build_prompt(request: dict, memories: Mapping[str, list[str]] | None = None, reflection: str | None = None) -> str:
    """Starts with what every thought shares, so that llama.cpp can reuse it (see brain/README.md).

    `memories` are those of everyone it's about, by villager id. `reflection` is the villager's last one.
    """
    kind = request["trigger"]["kind"]
    villager = request["villager"]
    situation = request["situation"]
    if request["trigger"]["kind"] == "idea":
        return _idea_prompt(request, memories or {})
    return TEMPLATE.substitute(
        extra_rules=_extra_rules(request),
        name=villager["name"],
        age=villager["age"],
        life_stage=villager["life_stage"],
        traits=_numbers(villager["traits"]),
        skills=_numbers(villager["skills"]),
        trust=f"{villager['trust']:.2f}",
        fear=f"{villager['fear']:.2f}",
        needs=_needs_in_words(talks.needs_for_talk(villager["needs"]) if kind == "meeting" else villager["needs"])
        or "all fine",
        time_text=situation["time_text"],
        weather=f"- Weather: {situation['weather']}\n" if "weather" in situation else "",
        place=villager["place"],
        activity=villager["activity"],
        stores=_numbers(situation["stores"]),
        trigger=_trigger_text(request["trigger"]),
        people=_reflection_section(request, reflection) + _people(request, memories or {}),
        menu="\n".join(_menu_lines(request["menu"])),
    )


def _idea_prompt(request: dict, memories: Mapping[str, list[str]]) -> str:
    villager, about = request["villager"], request["idea"]
    return IDEA_TEMPLATE.substitute(
        name=villager["name"],
        age=villager["age"],
        life_stage=villager["life_stage"],
        traits=_numbers(villager["traits"]),
        time_text=request["situation"]["time_text"],
        place=villager["place"],
        stores=_numbers(request["situation"]["stores"]),
        problems="\n".join(f"- {problem}" for problem in about["problems"]) or "Nothing in particular",
        known="\n".join(f"- {known}" for known in about["known"] if not known.startswith(ON_THE_BOARD)),
        people=_memory_section(villager["name"], memories.get(villager["id"], [])),
        asked=_asked_section(about["known"]),
    )


def _asked_section(known: list[str]) -> str:
    """The last thing it reads, because otherwise the model asks for the same thing again and again."""
    titles = [t for line in known if line.startswith(ON_THE_BOARD) for t in line[len(ON_THE_BOARD) :].split(", ")]
    if not titles:
        return ""
    lines = "\n".join(f"- {title}" for title in titles)
    return (
        f"\n\n## Already asked for\n\n{lines}\n\n"
        "The god knows about these. Your idea has to be about another problem, or another part of life here."
    )


def _response(request: dict, status: str) -> dict:
    return {"re": request["request_id"], "villager_id": request["villager"]["id"], "status": status}


def _target_ids(entry: dict) -> list[str]:
    return [target["id"] for target in entry.get("targets", [])]


def _choice(entry: dict) -> dict:
    targets = _target_ids(entry)
    return {"action": {"const": entry["id"]}, "target": {"enum": targets} if targets else {"type": "null"}}


def _propose_choice(request: dict) -> dict:
    if "proposals" not in request:
        return {}
    offer = request["proposals"]
    choices = [{"type": "null"}]
    if offer["buildings"]:
        buildings = [building["id"] for building in offer["buildings"]]
        near = [place["id"] for place in offer["near"]]
        choices.append(_object({"building": {"enum": buildings}, "near": {"enum": [*near, None]}, "reason": LINE}))
    if offer.get("open"):
        choices.append(_object({"request_id": {"enum": [asked["id"] for asked in offer["open"]]}}))
    return {"propose": {"anyOf": choices}}


def _object(fields: dict, optional: dict | None = None) -> dict:
    properties = fields | (optional or {})
    return {"type": "object", "additionalProperties": False, "required": list(fields), "properties": properties}


def _extra_rules(request: dict) -> str:
    kind = request["trigger"]["kind"]
    if kind == "command":
        villager = request["villager"]
        return Template(COMMAND_RULES).substitute(
            name=villager["name"],
            trust=_in_words(villager["trust"], TRUST, NO_TRUST),
            fear=_in_words(villager["fear"], FEAR, NO_FEAR),
        )
    if kind == "morning_plan":
        if "proposals" in request:
            return PLAN_RULES.replace(LEAVE_OUT_THEN, EMPTY_THEN) + _propose_rules(request)
        return PLAN_RULES
    if kind == "evening_reflection":
        return REFLECTION_RULES
    if kind == "meeting":
        partners = " and ".join(other["name"] for other in request.get("others", []))
        return Template(MEETING_RULES).substitute(
            name=request["villager"]["name"],
            partner=partners or "the other",
            topic=request.get("topic", "their day"),
            way=talks.way_of_talking(request),
        )
    return ""


def _propose_rules(request: dict) -> str:
    if "proposals" not in request:
        return ""
    offer = request["proposals"]
    needs = "".join(f"- {need}\n" for need in offer.get("village_needs", []))
    needs = f"\nWhat only a new building would change:\n\n{needs}" if needs else ""
    forms, offered = "", ""
    if offer["buildings"]:
        forms += ASK_FORM
        offered = Template(ASK_OFFER).substitute(
            buildings="\n".join(f"- building {b['id']}: {b['label']} ({b['detail']})" for b in offer["buildings"]),
            near=", ".join(place["id"] for place in offer["near"]),
        )
    if offer.get("open"):
        forms += BACK_FORM
        asked = "".join(f"- request {r['id']}: {r['title']} ({r['backers']} want it)\n" for r in offer["open"])
        needs += f"\nWhat others already asked the god for:\n\n{asked}"
    return Template(PROPOSE_RULES).substitute(needs=needs, forms=forms, offered=offered)


def _reflection_section(request: dict, reflection: str | None) -> str:
    if reflection is None:
        return ""
    return f"\n## What {request['villager']['name']} thought at the end of an earlier day\n\n{reflection}\n"


def _people(request: dict, memories: Mapping[str, list[str]]) -> str:
    """What the villager remembers, and who it's about. What both in a talk remember is only told once."""
    kind = request["trigger"]["kind"]
    villager = request["villager"]
    if kind == "evening_reflection":
        day = memories.get(villager["id"]) or ["Nothing worth remembering happened"]
        return f"\n## {villager['name']}'s day, from morning to evening\n\n" + "".join(f"- {m}\n" for m in day)
    if kind not in ("meeting", "morning_plan"):
        return ""
    text = _memory_section(villager["name"], memories.get(villager["id"], []))
    if kind == "morning_plan":
        others = [f"- {o['name']}: they {_feeling(o['relationship'])}\n" for o in request.get("others", [])]
        return text + (f"\n## How {villager['name']} gets along with others\n\n" + "".join(others) if others else "")
    for other in request.get("others", []):
        text += f"\n## {other['name']}\n\n- Traits: {_numbers(other['traits'])}\n"
        if "needs" in other:
            text += _needs_line(talks.needs_for_talk(other["needs"]))
        text += f"- {villager['name']} and {other['name']} {_feeling(other['relationship'])}.\n"
        shared = memories.get(villager["id"], [])
        text += _memory_section(other["name"], [m for m in memories.get(other["id"], []) if m not in shared])
    return text


def _needs_line(needs: Mapping[str, float]) -> str:
    return f"- Needs: {_needs_in_words(needs)}\n" if needs else ""


def _needs_in_words(needs: Mapping[str, float]) -> str:
    """For example "hunger fine, rest a problem". As a number, the model took a hunger of 100 for very hungry."""
    limits = content.load_need_limits(content.CONTENT)
    return ", ".join(f"{name} {limits.describe(name, value)}" for name, value in needs.items())


def _feeling(score: float) -> str:
    """In words, because the model hardly reacted to the number. The steps are placeholders."""
    return _in_words(score, FEELINGS, "are rivals and can't stand each other")


def _in_words(score: float, steps: tuple[tuple[float, str], ...], otherwise: str) -> str:
    return next((words for least, words in steps if score >= least), otherwise)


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
