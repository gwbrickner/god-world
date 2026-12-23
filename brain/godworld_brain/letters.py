"""Villagers write to the god (#333): one thought for each letter, about a reason that the sim gives them."""

from godworld_brain import chat, thoughts
from godworld_brain.llm import LLM, Failure
from godworld_brain.minds import NO_MINDS, Minds
from godworld_brain.thought_log import ThoughtLog

KIND = "letter"

TEMPLATE = thoughts.template("letter_prompt.txt")

MAX_LETTER = 400
MAX_TOKENS = 160

WHY = {
    "thanks": "You're grateful to the god for it. Say thank you, in your own way.",
    "big": "Something big happened in your life.",
    "worry": "You're worried, and it has been going on for days.",
    "hurt": "The god hurt you, and you don't know what for.",
}

SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": ["letter"],
    "properties": {"letter": {"type": "string", "minLength": 1, "maxLength": MAX_LETTER}},
}


async def think(request: dict, llm: LLM, thought_log: ThoughtLog | None = None, minds: Minds = NO_MINDS) -> dict:
    """The action_response to a letter request. Costs one model call, and nobody is waiting for it."""
    villager = request["villager"]
    memories = minds.memories(villager["id"], KIND)
    reflection = minds.reflection(villager["id"])
    messages = [{"role": "user", "content": build_prompt(request, memories, reflection)}]
    reply = await llm.ask(messages, SCHEMA, MAX_TOKENS, can_wait=True)
    if thought_log is not None:
        thought_log.write(request, messages, reply, {villager["id"]: memories}, reflection)
    if isinstance(reply.answer, Failure):
        return thoughts.failed(request, reply.answer.reason)
    text = " ".join(reply.answer["letter"].split())
    if not text:
        return thoughts.failed(request, "the letter is empty")
    return thoughts.response_to(request, "ok") | {"letter": text}


def build_prompt(request: dict, memories: list[str], reflection: str | None) -> str:
    doing = "It's evening, and you sit down to write."
    return TEMPLATE.substitute(
        **thoughts.era(request),
        about_you=chat.about_you(request, doing, memories, reflection),
        why=WHY[request["letter"]["why"]],
        about=request["letter"]["about"],
        name=request["villager"]["name"],
    )
