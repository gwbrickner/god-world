"""The village's daily news: a sentence or two about what happened that day (decision 0040)."""

from pathlib import Path
from string import Template

from godworld_brain.llm import LLM, Failure
from godworld_brain.minds import NO_MINDS, Minds
from godworld_brain.thought_log import ThoughtLog
from godworld_brain.thoughts import failed, response_to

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
    reply = await llm.ask(messages, SCHEMA)
    if thought_log is not None:
        thought_log.write(request, messages, reply, {}, None)
    if isinstance(reply.answer, Failure):
        return failed(request, reply.answer.reason)
    text = " ".join(reply.answer["news"].split())
    if not text:
        return failed(request, "the news is empty")
    return response_to(request, "ok") | {"news": text}


def build_prompt(request: dict) -> str:
    news = request["news"]
    return TEMPLATE.substitute(date=news["date_text"], lines="\n".join(f"- {line}" for line in news["lines"]))
