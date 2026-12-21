"""While you were away: a few sentences to the god on what happened since they last looked (decision 0036)."""

from pathlib import Path
from string import Template

from godworld_brain.llm import LLM, Failure
from godworld_brain.minds import NO_MINDS, Minds
from godworld_brain.thought_log import ThoughtLog
from godworld_brain.thoughts import failed, response_to

TEMPLATE = Template((Path(__file__).parent / "recap_prompt.txt").read_text())

MAX_RECAP = 600

SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": ["recap"],
    "properties": {"recap": {"type": "string", "minLength": 1, "maxLength": MAX_RECAP}},
}


async def think(request: dict, llm: LLM, thought_log: ThoughtLog | None = None, minds: Minds = NO_MINDS) -> dict:
    """The action_response to a recap request. Costs one model call. No villager gets to remember it."""
    recap = request["recap"]
    reflections = minds.reflections_since(recap["since_tick"], list(recap["names"]))
    messages = [{"role": "user", "content": build_prompt(request, reflections)}]
    reply = await llm.ask(messages, SCHEMA)
    if thought_log is not None:
        by_villager: dict[str, list[str]] = {}
        for villager_id, text in reflections:
            by_villager.setdefault(villager_id, []).append(text)
        thought_log.write(request, messages, reply, by_villager, None)
    if isinstance(reply.answer, Failure):
        return failed(request, reply.answer.reason)
    text = " ".join(reply.answer["recap"].split())
    if not text:
        return failed(request, "the recap is empty")
    return response_to(request, "ok") | {"recap": text}


def build_prompt(request: dict, reflections: list[tuple[str, str]]) -> str:
    """`reflections` are villager ids and what each thought, oldest first."""
    recap = request["recap"]
    return TEMPLATE.substitute(
        since_text=recap["since_text"],
        time_text=request["situation"]["time_text"],
        lines=_bullets(recap["lines"]),
        reflections=_bullets([f"{recap['names'][villager_id]}: {text}" for villager_id, text in reflections]),
    )


def _bullets(lines: list[str]) -> str:
    return "\n".join(f"- {line}" for line in lines or ["nothing that anyone noted"])
