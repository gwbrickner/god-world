"""The god talks with one villager (#332): the prompt, the answer while it's written, and what they remember of it.

All prompts of one chat begin with the same text, so that the model only has to read the new lines. That's why
memories, needs and the time are those from when it began.
"""

import json
import re
import time
from collections.abc import Awaitable, Callable

from godworld_brain import thoughts
from godworld_brain.llm import LLM, Failure
from godworld_brain.minds import NO_MINDS, Minds
from godworld_brain.thought_log import ThoughtLog

KIND = "chat"

TEMPLATE = thoughts.template("chat_prompt.txt")
ABOUT_YOU = thoughts.template("about_you.txt")

# What a scholar cares about most, and how far they are with their question (#733).
BENTS = {
    "plants": "what grows",
    "buildings": "how things are built",
    "sick": "the sick, and what makes them well again",
    "stars": "the stars, and how time goes by",
    "nicer": "what makes life nicer",
}
STEPS = {
    "look": "So far you only watch",
    "think": "You've watched, and now you think it over",
    "try": "You're trying something out",
    "tell": "Something worked, and you show it to the others",
}

MAX_SAYS = 240
# The sim never lists more people than this, so there may be others.
MANY = 12
MAX_ABOUT = 120
MAX_TOKENS = 120
TONES = ("warm", "neutral", "tense")

# So that a message goes out about twice a second and not for every word.
SECONDS_BETWEEN_PARTS = 0.5

ANSWER = {
    "type": "object",
    "additionalProperties": False,
    "required": ["says", "asks"],
    "properties": {"says": {"type": "string", "minLength": 1, "maxLength": MAX_SAYS}, "asks": {"type": "boolean"}},
}
SUMMARY = {
    "type": "object",
    "additionalProperties": False,
    "required": ["about", "tone"],
    "properties": {
        "about": {"type": "string", "minLength": 1, "maxLength": MAX_ABOUT},
        "tone": {"enum": list(TONES)},
    },
}

LAST = '\nAnswer the god\'s last line as {name}, with "says" and "asks".\n'
ENDED = (
    "\nThe talk is over. Now sum it up instead. Answer only with JSON:"
    ' {{"about": "<what the two talked about, told by somebody else, as in: the leaking roof and whether winter'
    ' will be hard. Never I or my; at most 100 characters>", "tone": "<how the god treated {name}: warm if the god'
    " was kind anywhere in it, with praise, thanks, comfort or care; tense if the god scolded, doubted or threatened;"
    ' neutral if it was only questions and news>"}}\n'
)

# The words so far in an answer that isn't finished: everything up to a quote that isn't escaped.
_SAYS = re.compile(r'"says"\s*:\s*"((?:[^"\\]|\\(?:["\\/bfnrt]|u[0-9a-fA-F]{4}))*)')

# A question is only a request if it has one of these in it. The model often takes "What did you do today?" for one.
ASKING = ("can you", "could you", "will you", "would you", "please")

SendPart = Callable[[dict], Awaitable[object]]


class Chats:
    """The chat that's going on. There's only one at a time."""

    def __init__(self, send_part: SendPart | None = None, clock: Callable[[], float] = time.monotonic) -> None:
        self._send_part = send_part
        self._clock = clock
        self._whose = ""
        self._head = ""  # what all its prompts begin with
        self._memories: list[str] = []
        self._reflection: str | None = None

    async def think(
        self, request: dict, llm: LLM, thought_log: ThoughtLog | None = None, minds: Minds = NO_MINDS
    ) -> dict:
        """The action_response to a chat request. Costs one model call."""
        villager = request["villager"]
        lines = request["chat"]["lines"]
        has_ended = request["chat"].get("ended", False)
        is_first = not any(line["from"] == "villager" for line in lines)
        if self._whose != villager["id"] or (is_first and not has_ended):
            self._begin(request, minds)
        messages = [{"role": "user", "content": self._head + _talk(lines, villager["name"], has_ended)}]
        if has_ended:
            reply = await llm.ask(messages, SUMMARY, MAX_TOKENS)
        else:
            reply = await llm.ask_aloud(messages, ANSWER, self._reader(request), MAX_TOKENS)
        if thought_log is not None:
            thought_log.write(request, messages, reply, {villager["id"]: self._memories}, self._reflection)
        if has_ended:
            self._whose = ""
        if isinstance(reply.answer, Failure):
            return thoughts.failed(request, reply.answer.reason)
        words = "about" if has_ended else "says"
        text = " ".join(reply.answer[words].split())
        if not text:
            return thoughts.failed(request, "they said nothing")
        said = reply.answer | {words: text}
        if not has_ended:
            said["asks"] = said["asks"] and may_be_a_request(lines)
        return thoughts.response_to(request, "ok") | {"chat": said}

    def _begin(self, request: dict, minds: Minds) -> None:
        villager = request["villager"]
        self._whose = villager["id"]
        self._memories = minds.memories(villager["id"], KIND)
        self._reflection = minds.reflection(villager["id"])
        self._head = build_head(request, self._memories, self._reflection)

    def _reader(self, request: dict) -> Callable[[str], Awaitable[None]]:
        """Sends what's written so far, now and then."""
        sent = ""
        sent_at = -SECONDS_BETWEEN_PARTS

        async def on_text(raw: str) -> None:
            nonlocal sent, sent_at
            now = self._clock()
            if self._send_part is None or now - sent_at < SECONDS_BETWEEN_PARTS:
                return
            words = words_so_far(raw)
            if words and words != sent:
                sent, sent_at = words, now
                await self._send_part(
                    {"re": request["request_id"], "villager_id": request["villager"]["id"], "so_far": words}
                )

        return on_text


def may_be_a_request(lines: list[dict]) -> bool:
    """Whether the god's last line can be one at all, whatever the model says."""
    last = next((line["text"] for line in reversed(lines) if line["from"] == "god"), "")
    words = " ".join(last.lower().split())
    return not words.endswith("?") or any(ask in words for ask in ASKING)


def words_so_far(raw: str) -> str:
    """What they say, from an answer that's still being written."""
    found = _SAYS.search(raw)
    if found is None:
        return ""
    # Half of a character that takes two escapes is left out until the other half is there.
    words = json.loads(f'"{found[1]}"').encode("utf-16", "ignore").decode("utf-16", "ignore")
    return " ".join(words.split())[:MAX_SAYS]


def build_head(request: dict, memories: list[str], reflection: str | None) -> str:
    doing = f"You were busy: {request['villager']['activity']}. You stopped for the god."
    if request["chat"].get("was_asleep"):
        doing = "You were asleep, and the god woke you up just now. You're still sleepy."
    return TEMPLATE.substitute(**thoughts.era(request), about_you=about_you(request, doing, memories, reflection))


def about_you(request: dict, doing: str, memories: list[str], reflection: str | None) -> str:
    """Who they are, told to them. For everything they say to the god themselves."""
    villager = request["villager"]
    situation = request["situation"]
    is_child = villager["life_stage"] == "child"
    remembered = "".join(f"- {text}\n" for text in memories)
    return ABOUT_YOU.substitute(
        name=villager["name"],
        age=villager["age"],
        child="- You're a child and talk like one: short, simple words, about what you see and like.\n"
        if is_child
        else "",
        family=thoughts.family_line(villager.get("kin", [])) + thoughts.mourning_line(villager.get("mourning", [])),
        guild=f"- Guild: {villager['guild']}\n" if "guild" in villager else "",
        skills=f"- Skills: {thoughts.numbers(villager['skills'])}\n" if villager["skills"] else "",
        traits=thoughts.numbers(villager["traits"]),
        trust=thoughts.trust_in_words(villager["trust"]),
        fear=thoughts.fear_in_words(villager["fear"]),
        needs=thoughts.problems_in_words(villager["needs"]),
        time_text=situation["time_text"],
        weather=f"- Weather: {situation['weather']}\n" if "weather" in situation else "",
        place=villager["place"],
        doing=doing,
        study=_study(villager["study"]) if "study" in villager else "",
        others=_others(request),
        memories=f"\n## What you remember, newest first\n\n{remembered}" if memories else "",
        reflection=f"\n## What you thought at the end of an earlier day\n\n{reflection}\n" if reflection else "",
    )


def _study(study: dict) -> str:
    """What a scholar is working on for some days, so that one can talk with them about it (#733)."""
    if "question" not in study:
        return f"- As a scholar you care most about {BENTS[study['bent']]}\n"
    failed = study["tried"]
    after = f", after {failed} {'try' if failed == 1 else 'tries'} that didn't work" if failed else ""
    return f"- As a scholar you've had one question for days: {study['question']} {STEPS[study['step']]}{after}\n"


def _others(request: dict) -> str:
    """Who lives here, as they see them. Without it the model makes up a neighbor when it's asked for one.

    One line for each feeling and not for each person, because the first answer waits until all of it is read.
    """
    others = request.get("others", [])
    if not others:
        return ""
    relations = {one["villager_id"]: one["relation"] for one in request["villager"].get("kin", [])}
    by_feeling: dict[str, list[str]] = {}
    for other in others:
        about = [f"your {relations[other['id']]}"] if other["id"] in relations else []
        if "age" in other:
            about.append(str(other["age"]))
        if "trade" in other:
            about.append(other["trade"])
        if other.get("feud"):
            about.append("your families are feuding")
        told = f"{other['name']} ({', '.join(about)})" if about else other["name"]
        by_feeling.setdefault(thoughts.feeling(other["relationship"]), []).append(told)
    lines = "".join(f"- You {feeling}: {', '.join(names)}\n" for feeling, names in by_feeling.items())
    more = "- A few more live here whom you hardly know. You don't name them.\n"
    if len(others) < MANY:
        more = f"- With you that's everybody: {len(others) + 1} people live here.\n"
    return f"\n## The people who live here\n\n{lines}{more}"


def _talk(lines: list[dict], name: str, has_ended: bool) -> str:
    """His words are the player's own, so each is on one line and in quotes."""
    said = ""
    for line in lines:
        words = " ".join(line["text"].replace('"', "'").split())
        if line["from"] == "note":
            said += f"- ({words})\n"
        else:
            said += f'- {"The god" if line["from"] == "god" else "You"}: "{words}"\n'
    return f"\n## The talk so far\n\n{said}" + (ENDED if has_ended else LAST).format(name=name)
