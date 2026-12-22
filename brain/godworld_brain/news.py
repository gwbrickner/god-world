"""The village's daily news: a sentence or two about what happened that day (decision 0040)."""

import logging
import re
from pathlib import Path
from string import Template

from godworld_brain.llm import LLM, Failure
from godworld_brain.minds import NO_MINDS, Minds
from godworld_brain.thought_log import ThoughtLog
from godworld_brain.thoughts import failed, response_to

log = logging.getLogger(__name__)

# What the news can't claim unless one of the day's lines says it: words in the news, and the words a line has then.
# Without this check the model announced a child on a day when nobody was born (#291).
CLAIMS = (
    (r"\b(born|birth|newborn|baby)\b", r"\b(born|expecting)\b"),
    (r"\b(arrived|newcomers?|strangers?)\b", r"\b(born|boat)\b"),
    (r"\b(wed|weds|wedding|married|marry)\b", r"\b(married|wedding)\b"),
    (r"\b(died|dead|death|passed away|buried|burial|funeral|rests)\b", r"\b(died|buried|funeral)\b"),
    (r"\b(god|god's|gods)\b", r"\bgod\b"),
    (r"\b(blessed|blessing|smiled upon)\b", r"\b(blessed|blessing)\b"),
)

# What matters most, the first that fits. Otherwise it's the day's last line.
HEADLINES = (
    r"\bentered a new age\b",
    r"\bwas born\b",
    r"\bgot married\b",
    r"\bdied\b",
    r"\bburied\b",
    r"\bcame to stay\b",
    r"\bfirst\b",
    r"\bworked out\b",
    r"\bgod\b",
)

ABOUT_THE_GOD = 'Say "the god" for the god.'
NOT_THE_GOD = "The god did nothing today, so don't mention the god."

TEMPLATE = Template((Path(__file__).parent / "news_prompt.txt").read_text())

MAX_NEWS = 240

SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": ["news"],
    "properties": {"news": {"type": "string", "minLength": 1, "maxLength": MAX_NEWS}},
}


async def think(request: dict, llm: LLM, thought_log: ThoughtLog | None = None, minds: Minds = NO_MINDS) -> dict:
    """The action_response to a news request. Costs one model call. It has nothing to do with anyone's `minds`."""
    messages = [{"role": "user", "content": build_prompt(request)}]
    reply = await llm.ask(messages, SCHEMA, can_wait=True)
    if thought_log is not None:
        thought_log.write(request, messages, reply, {}, None)
    if isinstance(reply.answer, Failure):
        return failed(request, reply.answer.reason)
    text = " ".join(reply.answer["news"].split())
    if not text:
        return failed(request, "the news is empty")
    lines = request["news"]["lines"]
    made_up = what_is_made_up(text, lines)
    if made_up:
        log.info("the news made up %r, so the headline goes out by itself: %s", made_up, text)
        text = f"{headline(lines)}."
    return response_to(request, "ok") | {"news": text}


def headline(lines: list[str]) -> str:
    """The line that matters most, by rule."""
    for pattern in HEADLINES:
        for line in lines:
            if re.search(pattern, line):
                return line
    return lines[-1]


def what_is_made_up(text: str, lines: list[str]) -> str:
    """A claim or a name in the news that none of the lines has, or ""."""
    day = " ".join(lines)
    for claim, proof in CLAIMS:
        found = re.search(claim, text, re.IGNORECASE)
        if found and not re.search(proof, day, re.IGNORECASE):
            return found[0]
    known = set(re.findall(r"[a-z]+", day.lower()))
    for sentence in re.split(r"(?<=[.!?:])\s+", text):
        for name in re.findall(r"\b[A-Z][a-z]+", sentence)[_starts_with_word(sentence) :]:
            if name.lower() not in known and f"{name.lower()}s" not in known and name.lower().rstrip("s") not in known:
                return name
    return ""


def _starts_with_word(sentence: str) -> int:
    """1 if the first capital is just the start of a sentence, which says nothing about a name."""
    return int(bool(re.match(r"\W*[A-Z][a-z]+", sentence)))


def build_prompt(request: dict) -> str:
    news = request["news"]
    return TEMPLATE.substitute(
        date=news["date_text"],
        lines="\n".join(f"- {line}" for line in news["lines"]),
        headline=headline(news["lines"]),
        god=ABOUT_THE_GOD if re.search(r"\bgod\b", " ".join(news["lines"])) else NOT_THE_GOD,
    )
