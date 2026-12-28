"""One villager thought: the prompt, what the model may answer, and the response.

Everything comes from the thought_request. The brain keeps no world state.
"""

import hashlib
import re
from collections.abc import Mapping, Sequence
from pathlib import Path
from string import Template

from godworld_brain import content, talks
from godworld_brain.llm import LLM, MAX_TOKENS, Failure, check_answer
from godworld_brain.minds import NO_MINDS, Minds
from godworld_brain.thought_log import ThoughtLog

MAX_LINE = 160

# How villagers talk to the god, in every prompt where their words can reach him. Never as a prayer.
TO_THE_GOD = (Path(__file__).parent / "to_the_god.txt").read_text().strip()


def template(name: str) -> Template:
    """That line goes in right away, so that all prompts of a kind still start with the same text."""
    return Template((Path(__file__).parent / name).read_text().replace("$to_the_god", TO_THE_GOD))


TEMPLATE = template("thought_prompt.txt")

# For kinds that were compared on real answers and were as good or better with it (#471): fewer words, first what's the
# same for everyone, and last what the answer should be about. A small model listens most to what it read last. Plans
# were tried in four ways, and each time nearly everyone went to pick berries, so they stay as they are.
SHORT_TEMPLATE = template("short_prompt.txt")
SHORT_FOR = ("meeting", "evening_reflection")

# A scholar has nothing to pick from a menu, so an idea has a prompt of its own.
IDEA_TEMPLATE = template("idea_prompt.txt")
LEARN_TEMPLATE = template("learn_prompt.txt")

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

- "summary": "<what was said, retold by a neighbor in the past tense, at most 100 characters>". Start with a first name.
  A small detail may be made up, but no events. Don't say that they talked, met or where.
"""

TONE_RULES = """\
- "tone": "<warm, neutral or tense>", which is how the two of them got along this time.
  Friends are mostly warm. Rivals are mostly tense: they complain, blame or mock.
"""

# Right before the answer. Further up, the summaries only said "a funny detail" or "a worry" (#471).
MEETING_LAST = """
## This talk

This time $way $topic. Say in the summary what exactly they said, such as "Ana asked Tom to help mend her roof before
the rain" or "Tom grumbled that the forest is too far for his old boots".
$mood"""

# When the sim has decided how the talk goes (#395), they only have to write it that way.
MOODS = {
    "warm": "This talk went well: the two of them enjoyed it, and the summary shows it.\n",
    "neutral": "This talk was an ordinary one between neighbors.\n",
    "tense": "This talk went badly: at least one of them left it annoyed or hurt, and the summary shows it.\n",
}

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

# Follows PLAN_RULES when there's something to ask or answer about courting (decision 0040). Always there then, for the
# same reason as "propose".
COURTSHIP_RULES = """
$name's love life goes in one more field, right after "then". It takes none of their time.
$asked
- "courtship": one of these, or null to leave things as they are:

$choices"""

# What each choice about courting means, with the other one's name.
COURTSHIP_CHOICES = {
    "court": "ask {name} to court",
    "propose": "ask {name}, whom they're courting, to marry them",
    "stay": "stay together with {name}, as now",
    "end": "break up with {name} for good, because they don't want them as a partner anymore",
}
COURTSHIP_ANSWERS = {
    "court": ("asked them to court", "become a couple with {name}", "turn {name} down"),
    "propose": ("asked them to marry", "get engaged to {name}", "turn the proposal down"),
}

# Follows them when there's a child to name (decision 0040). Always there then too.
NAME_RULES = """
$name is expecting a child, and it needs a name. That takes none of their time. Add one more field:

- "child_name": one of these names, whichever suits this family best, or null if they can't decide yet: $names
"""

# How two who court, or could, feel about each other, from this score up (-1 to 1). With this right above the choices,
# the model picks what fits: without it, it said yes to everyone and never proposed (#289). Placeholders.
LOVE = (
    (0.75, "are deeply in love"),
    (0.5, "are very close"),
    (0.25, "like each other, but the spark is fading"),
)
NO_LOVE = "have grown apart"

# How many goals can follow a plan's first one.
MAX_THEN = 2

REFLECTION_RULES = """
## Extra fields

- "reflection": "<two or three short sentences in the villager's own voice, looking back on today>".
  Say what mattered most, how it made them feel, and what they want to do about it. Don't list everything, and don't
  make up events. If hardly anything happened, say how such a quiet day felt.
"""

MAX_REFLECTION = 600

FIRST_ERA = "medieval"

# Nobody waits for these: people plan and look back while they sleep, and a scholar thinks as long as it takes.
CAN_WAIT = ("morning_plan", "evening_reflection", "idea")

# Follows REFLECTION_RULES once a week (decision 0026).
DRIFT_RULES = """
- "drift": how this past week changed who they are, or null if it didn't. Most weeks change little, so only name a
  trait if something that happened explains it: {"changes": [{"trait": <one of $traits>, "change": "much_less", "less",
  "more" or "much_more"}], "reason": "<one short sentence in the villager's own voice: what changed them>"}.
  Name one trait, or two at most.
"""

MAX_DRIFTS = 2
DRIFT_CHANGES = ["much_less", "less", "more", "much_more"]

# Shorter than a line, because the sim puts who talked and where in front of it.
MAX_SUMMARY = 100

# As in the action_response schema.
MAX_IDEA_TITLE = 60

# How the sim lists what's on the request board, in an idea's `known`.
ON_THE_BOARD = "on the board: "

# What a scholar's idea should do, with a problem and without one (#710).
SOLVES = "helps with the problem below"
MAKES_NICER = "makes life in the village nicer. It solves no problem"
NICER = (
    "No problem this time: something that makes life nicer, such as the evenings, the children, "
    "the animals, or how the village looks."
)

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
    week = minds.last_days(request["villager"]["id"], request["drift"]["days"]) if "drift" in request else []
    messages = [{"role": "user", "content": build_prompt(request, memories, reflection, week)}]
    reply = await llm.ask(messages, answer_schema(request), MAX_TOKENS * factor, can_wait=kind in CAN_WAIT)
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
        if answer.get("drift") is None:
            answer.pop("drift", None)
    if kind == "morning_plan":
        if (answer.get("courtship") or {}).get("choice") == "stay":
            answer["courtship"] = None  # nothing changes, and the sim doesn't have to know
        answer = {
            name: value
            for name, value in answer.items()
            if value or name not in ("then", "propose", "courtship", "child_name")
        }
        if "request_id" in answer.get("propose", {}):
            answer["back"] = answer.pop("propose")
    if "tech" in (answer.get("idea") or {}):
        answer["idea"] |= {"reason": answer["reason"]}  # asked for only once
    if kind == "meeting":
        talks.keep_told(request, to_tell, minds)
        if "mood" in request:
            answer["tone"] = request["mood"]
    minds.keep_thought(request["villager"]["id"], answer["reason"])
    return response_to(request, "ok") | answer


def response_to(request: dict, status: str) -> dict:
    """What every action_response has. Recaps and news are nobody's thoughts, so their answers name no villager."""
    whose = {"villager_id": request["villager"]["id"]} if "villager" in request else {}
    return {"re": request["request_id"], **whose, "status": status}


def dropped(request: dict) -> dict:
    return response_to(request, "dropped")


def failed(request: dict, reason: str) -> dict:
    return response_to(request, "failed") | {"error": " ".join(reason.split())[:MAX_LINE] or "unknown"}


def _what_is_left_of_plan(request: dict, raw: str, failure: Failure) -> dict | Failure:
    """The plan without the goals that aren't on the menu. llama.cpp can't write those, but another server may."""
    goal = {"action": {"type": "string"}, "target": {"type": ["string", "null"]}}
    then = {"type": "array", "maxItems": MAX_THEN, "items": _object(goal)}
    plan = check_answer(raw, _object(goal | {"reason": LINE}, {"then": then} | _plan_choices(request)))
    if isinstance(plan, Failure):
        return failure
    goals = [{"action": plan["action"], "target": plan["target"]}, *plan.get("then", [])]
    allowed = [(entry["id"], target) for entry in request["menu"] for target in _target_ids(entry) or [None]]
    left = [goal for goal in goals if (goal["action"], goal["target"]) in allowed]
    if not left:
        return failure
    extra = {name: plan[name] for name in ("courtship", "child_name", "propose") if plan.get(name)}
    return left[0] | {"reason": plan["reason"]} | ({"then": left[1:]} if left[1:] else {}) | extra


def answer_schema(request: dict) -> dict:
    """Allows only the menu's actions, each with one of its own targets. An idea has no action."""
    if request["trigger"]["kind"] == "idea" and "learn" in request["idea"]:
        techs = {"enum": [tech["id"] for tech in request["idea"]["learn"]]}
        tried = _object({"tech": techs, "title": LINE | {"maxLength": MAX_IDEA_TITLE}})
        return _object({"reason": LINE, "idea": tried})
    if request["trigger"]["kind"] == "idea":
        steps = [step["id"] for step in request["idea"].get("builds_on", [])]  # none from an older sim
        # What it grows out of comes before the title, so that the idea follows from it.
        step = {"builds_on": {"enum": steps}} if steps else {}
        idea = _object(step | {"title": LINE | {"maxLength": MAX_IDEA_TITLE}, "reason": LINE})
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
            tone = {} if "mood" in request else {"tone": {"enum": list(MOODS)}}
            options.append(_object(fields | {"summary": summary} | tone))
        elif request["trigger"]["kind"] == "evening_reflection":
            looking_back = {"reflection": LINE | {"maxLength": MAX_REFLECTION}}
            options.append(_object(fields | looking_back | _drift_choice(request)))
        elif request["trigger"]["kind"] == "morning_plan":
            goal = {"anyOf": [_object(other) for other in choices]}
            then = {"type": "array", "maxItems": MAX_THEN, "items": goal}
            if _plan_choices(request):
                options.append(_object(fields | {"then": then} | _plan_choices(request)))
            else:
                options.append(_object(fields, {"then": then | {"minItems": 1}}))
        else:
            options.append(_object(fields))
    return {"anyOf": options}


def build_prompt(
    request: dict,
    memories: Mapping[str, list[str]] | None = None,
    reflection: str | None = None,
    week: Sequence[str] = (),
) -> str:
    """Starts with what every thought shares, so that llama.cpp can reuse it (see brain/README.md).

    `memories` are those of everyone it's about, by villager id. `reflection` is the villager's last one.
    `week` is how they saw each day of it, when the week is what they look back on.
    """
    kind = request["trigger"]["kind"]
    villager = request["villager"]
    situation = request["situation"]
    if request["trigger"]["kind"] == "idea":
        return _idea_prompt(request, memories or {})
    if kind in SHORT_FOR:
        return _short_prompt(request, memories or {}, reflection, week)
    return TEMPLATE.substitute(
        **era(request),
        extra_rules=_extra_rules(request),
        name=villager["name"],
        age=villager["age"],
        life_stage=villager["life_stage"],
        family=family_line(villager.get("kin", []))
        + mourning_line(villager.get("mourning", []))
        + _habits_line(villager.get("habits", []))
        + _reputation_line(villager)
        + (f"- Guild: {villager['guild']}\n" if "guild" in villager else "")
        + (f"- Treasures they found: {', '.join(villager['treasures'])}\n" if villager.get("treasures") else ""),
        traits=numbers(villager["traits"]),
        skills=numbers(villager["skills"]),
        trust=f"{villager['trust']:.2f}",
        fear=f"{villager['fear']:.2f}",
        needs=_needs_in_words(villager["needs"]),
        time_text=situation["time_text"],
        weather=(f"- Weather: {situation['weather']}\n" if "weather" in situation else "")
        + (f"- What people avoid: {'; '.join(situation['taboos'])}\n" if situation.get("taboos") else ""),
        place=villager["place"],
        activity=villager["activity"],
        stores=numbers(situation["stores"]),
        trigger=_trigger_text(request["trigger"]),
        people=_past_section(request, reflection, week) + _people(request, memories or {}),
        menu="\n".join(_menu_lines(request["menu"])),
    )


def _short_prompt(request: dict, memories: Mapping[str, list[str]], reflection: str | None, week: Sequence[str]) -> str:
    is_talk = request["trigger"]["kind"] == "meeting"
    villager = request["villager"]
    situation = request["situation"]
    known_for = _reputation_line(villager) + (f"- Guild: {villager['guild']}\n" if "guild" in villager else "")
    return SHORT_TEMPLATE.substitute(
        **era(request),
        rules=_talk_rules(request) if is_talk else _extra_rules(request),
        name=villager["name"],
        age=villager["age"],
        life_stage=villager["life_stage"],
        family=family_line(villager.get("kin", []))
        + mourning_line(villager.get("mourning", []))
        + (known_for if is_talk else _habits_line(villager.get("habits", [])))
        + (f"- Treasures they found: {', '.join(villager['treasures'])}\n" if villager.get("treasures") else ""),
        traits=numbers(villager["traits"]),
        skills=f"- Skills: {numbers(villager['skills'])}\n" if villager["skills"] else "",
        trust=f"{villager['trust']:.2f}",
        fear=f"{villager['fear']:.2f}",
        people=_past_section(request, reflection, week) + _people(request, memories),
        needs=problems_in_words(talks.needs_for_talk(villager["needs"]) if is_talk else villager["needs"]),
        time_text=situation["time_text"],
        weather=(f"- Weather: {situation['weather']}\n" if "weather" in situation else "")
        + (f"- What people avoid: {'; '.join(situation['taboos'])}\n" if situation.get("taboos") else ""),
        place=villager["place"],
        activity=villager["activity"],
        stores=numbers(situation["stores"]),
        trigger=_trigger_text(request["trigger"]),
        menu="\n".join(_short_menu_lines(request["menu"])),
        last=_about_this_talk(request) if is_talk else "",
    )


def _talk_rules(request: dict) -> str:
    """The same for every talk, so without names or topics."""
    return MEETING_RULES if "mood" in request else MEETING_RULES + TONE_RULES


def _about_this_talk(request: dict) -> str:
    return Template(MEETING_LAST).substitute(
        topic=request.get("topic", "their day"),
        way=talks.way_of_talking(request),
        mood=MOODS[request["mood"]] if "mood" in request else "\n",
    )


def family_line(kin: list[dict]) -> str:
    """Only who they are to each other: villagers have no gender (decision 0039)."""
    if not kin:
        return ""
    return "- Family: " + ", ".join(f"{one['name']} ({_relation(one)})" for one in kin) + "\n"


def mourning_line(names: list[str]) -> str:
    return (
        f"- Grieving for {' and '.join(names)}, who died days ago. It weighs on everything they do.\n" if names else ""
    )


def _habits_line(habits: list[str]) -> str:
    return f"- Habits: {' and '.join(habits)}, also without planning it\n" if habits else ""


def _reputation_line(villager: dict) -> str:
    return f"- Family: one of {villager['reputation']}, as others say\n" if "reputation" in villager else ""


def _relation(one: dict) -> str:
    relation = f"{one['relation']}, {one['stage']}" if "stage" in one else one["relation"]
    return f"{relation}, dead" if one.get("dead") else relation


def era(request: dict) -> dict[str, str]:
    """The era's words for a prompt. An unknown one is the first: then the sim is newer than this brain."""
    eras = content.load_eras()
    name, line = eras.get(request["situation"].get("era", FIRST_ERA), eras[FIRST_ERA])
    return {"era": name, "era_line": line}


def _idea_prompt(request: dict, memories: Mapping[str, list[str]]) -> str:
    villager, about = request["villager"], request["idea"]
    if "learn" in about:
        own = {"learn": "\n".join(f"- {tech['id']}: {tech['label']}. {tech['line']}" for tech in about["learn"])}
    else:
        known = [f"- {known}" for known in about["known"] if not known.startswith(ON_THE_BOARD)]
        steps = "\n".join(f"- {step['id']}: {step['label']}" for step in about.get("builds_on", []))
        own = {"known": "\n".join(known), "asked": _asked_section(about["known"]), "steps": steps or "Anything"}
        own["aim"] = SOLVES if about["problems"] else MAKES_NICER
        own["tried"] = _tried_section(villager["name"], about.get("tried", []))
        own["examples"] = _examples_section(about.get("examples", []))  # none from an older sim
    return (LEARN_TEMPLATE if "learn" in about else IDEA_TEMPLATE).substitute(
        **era(request),
        name=villager["name"],
        age=villager["age"],
        life_stage=villager["life_stage"],
        traits=numbers(villager["traits"]),
        time_text=request["situation"]["time_text"],
        place=villager["place"],
        stores=numbers(request["situation"]["stores"]),
        problems="\n".join(f"- {problem}" for problem in about["problems"])
        or ("Nothing in particular" if "learn" in about else NICER),
        people=_memory_section(villager["name"], memories.get(villager["id"], [])),
        **own,
    )


def _tried_section(name: str, tried: list[str]) -> str:
    """What failed for the same question, so that they think of another way (#733)."""
    if not tried:
        return ""
    lines = "\n".join(f"- {line}" for line in tried)
    return f"\n## What {name} has tried for it\n\nThink of another way this time.\n\n{lines}\n"


def _examples_section(examples: list[dict]) -> str:
    """From the book of ideas (#733), so that it knows what a good idea is like."""
    if not examples:
        return ""
    lines = "\n".join(f'- {one["title"]}: "{one["reason"]}"' for one in examples)
    return (
        "\n## Good ideas for a village like this\n\n"
        "Take one of them, change it, or have one of your own that's as small and as useful:\n\n"
        f"{lines}\n"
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


def _plan_choices(request: dict) -> dict:
    """The fields of a plan besides its goals. Each can be null."""
    name = {"child_name": {"enum": [*request["name_child"]["names"], None]}} if "name_child" in request else {}
    return _courtship_choice(request) | name | _propose_choice(request)


def _courtship_choice(request: dict) -> dict:
    if "courtship" not in request:
        return {}
    options = [
        _object({"choice": {"const": c}, "villager_id": {"const": i}}) for c, i, _ in _courtship_options(request)
    ]
    return {"courtship": {"anyOf": [{"type": "null"}, *options]}}


def _courtship_options(request: dict) -> list[tuple[str, str, str]]:
    """Every choice about courting: what to answer, the other one's id and what it means.

    In another order for each request, so that the first one has no advantage.
    """
    offer = request["courtship"]
    options = []
    if "answer" in offer:
        one = offer["answer"]
        _, accept, decline = COURTSHIP_ANSWERS[one["step"]]
        options += [("accept", one["id"], accept.format(**one)), ("decline", one["id"], decline.format(**one))]
    options += [(o["step"], o["id"], COURTSHIP_CHOICES[o["step"]].format(**o)) for o in offer.get("ask", [])]
    if "can_end" in offer:
        # Staying is a choice of its own. With only "end" on the list, happy couples broke up.
        one = offer["can_end"]
        options += [(choice, one["id"], COURTSHIP_CHOICES[choice].format(**one)) for choice in ("stay", "end")]
    return sorted(options, key=lambda o: hashlib.md5(f"{request['request_id']} {o[0]} {o[1]}".encode()).digest())


def _love_line(request: dict) -> str:
    """How they feel about everyone they could choose something about."""
    offer = request["courtship"]
    names = {o["id"]: o["name"] for o in [offer.get("can_end"), offer.get("answer"), *offer.get("ask", [])] if o}
    feelings = {other["id"]: other["relationship"] for other in request.get("others", [])}
    lines = [
        f"{request['villager']['name']} and {name} {_in_words(feelings[one], LOVE, NO_LOVE)}."
        for one, name in names.items()
        if one in feelings
    ]
    return f"\n{' '.join(lines)} Their choice fits that.\n" if lines else ""


def _drift_choice(request: dict) -> dict:
    """Always there when it's asked for, if need be as null: a field that may be left out is never added (#229)."""
    if "drift" not in request:
        return {}
    change = _object({"trait": {"enum": sorted(request["villager"]["traits"])}, "change": {"enum": DRIFT_CHANGES}})
    changes = {"type": "array", "minItems": 1, "maxItems": MAX_DRIFTS, "items": change}
    return {"drift": {"anyOf": [_object({"changes": changes, "reason": LINE}), {"type": "null"}]}}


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
            trust=trust_in_words(villager["trust"]),
            fear=fear_in_words(villager["fear"]),
        )
    if kind == "morning_plan":
        if _plan_choices(request):
            rules = PLAN_RULES.replace(LEAVE_OUT_THEN, EMPTY_THEN)
            return rules + _courtship_rules(request) + _name_rules(request) + _propose_rules(request)
        return PLAN_RULES
    if kind == "evening_reflection":
        if "drift" not in request:
            return REFLECTION_RULES
        traits = ", ".join(sorted(request["villager"]["traits"]))
        return REFLECTION_RULES + DRIFT_RULES.replace("$traits", traits)
    return ""


def _courtship_rules(request: dict) -> str:
    if "courtship" not in request:
        return ""
    asked = ""
    if "answer" in request["courtship"]:
        one = request["courtship"]["answer"]
        asked = f"\n{one['name']} {COURTSHIP_ANSWERS[one['step']][0]}, and is waiting for an answer.\n"
    lines = [
        f'  - {{"choice": "{choice}", "villager_id": "{villager_id}"}} to {meaning}\n'
        for choice, villager_id, meaning in _courtship_options(request)
    ]
    return Template(COURTSHIP_RULES).substitute(
        name=request["villager"]["name"], asked=asked + _love_line(request), choices="".join(lines)
    )


def _name_rules(request: dict) -> str:
    if "name_child" not in request:
        return ""
    names = ", ".join(request["name_child"]["names"])
    return Template(NAME_RULES).substitute(name=request["villager"]["name"], names=names)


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


def _past_section(request: dict, reflection: str | None, week: Sequence[str]) -> str:
    if week:
        days = "".join(f"- {text}\n" for text in week)
        return f"\n## How {request['villager']['name']} saw the past days, oldest first\n\n{days}"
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
        text += _dream_section(villager["name"], request.get("dream", ""))
        others = [f"- {o['name']}: they {feeling(o['relationship'])}\n" for o in request.get("others", [])]
        return text + (f"\n## How {villager['name']} gets along with others\n\n" + "".join(others) if others else "")
    for other in request.get("others", []):
        text += f"\n## {other['name']}\n\n- Traits: {numbers(other['traits'])}\n"
        text += _reputation_line(other)
        if "needs" in other:
            text += _needs_line(talks.needs_for_talk(other["needs"]))
        text += f"- {villager['name']} and {other['name']} {feeling(other['relationship'])}.\n"
        if other.get("feud"):
            text += "- Their families are feuding.\n"
        shared = memories.get(villager["id"], [])
        text += _memory_section(other["name"], [m for m in memories.get(other["id"], []) if m not in shared])
    return text


def _dream_section(name: str, dream: str) -> str:
    """What the god sent them (#329): the player's own words, so on one line, in quotes, and never as an order."""
    if not dream:
        return ""
    words = " ".join(dream.replace('"', "'").split())
    return (
        f'\n## A dream\n\nLast night {name} dreamt of this: "{words}"\n'
        "It was a dream and no order. They may do something about it, wonder about it, tell somebody or forget it.\n"
    )


def _needs_line(needs: Mapping[str, float]) -> str:
    return f"- Needs: {problems_in_words(needs)}\n" if needs else ""


def problems_in_words(needs: Mapping[str, float]) -> str:
    """For example "rest a problem, the others fine"."""
    limits = content.load_need_limits(content.CONTENT)
    words = {name: limits.describe(name, value) for name, value in needs.items()}
    wrong = [f"{name} {word}" for name, word in words.items() if word != "fine"]
    if not wrong:
        return "all fine"
    return ", ".join(wrong) + (", the others fine" if len(wrong) < len(words) else "")


def _needs_in_words(needs: Mapping[str, float]) -> str:
    """For example "hunger fine, rest a problem". As a number, the model took a hunger of 100 for very hungry."""
    limits = content.load_need_limits(content.CONTENT)
    return ", ".join(f"{name} {limits.describe(name, value)}" for name, value in needs.items())


def feeling(score: float) -> str:
    """In words, because the model hardly reacted to the number. The steps are placeholders."""
    return _in_words(score, FEELINGS, "are rivals and can't stand each other")


def trust_in_words(trust: float) -> str:
    return _in_words(trust, TRUST, NO_TRUST)


def fear_in_words(fear: float) -> str:
    return _in_words(fear, FEAR, NO_FEAR)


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


def _short_menu_lines(menu: list[dict]) -> list[str]:
    """One line for each action. A target's label only when its id doesn't say the same already."""
    lines = []
    for entry in menu:
        targets = "; ".join(_target_text(target) for target in entry.get("targets", []))
        lines.append(f"- {entry['id']}: {entry['hint']}" + (f" Targets: {targets}" if targets else ""))
    return lines


def _target_text(target: dict) -> str:
    label = target["label"].lower().removeprefix("the ")
    is_clear = re.sub(r"[_\d]+", " ", target["id"]).strip() == label
    return target["id"] if is_clear else f"{target['id']} ({target['label']})"


def numbers(values: Mapping[str, float]) -> str:
    return ", ".join(f"{name} {round(value, 2):g}" for name, value in values.items()) or "none"
