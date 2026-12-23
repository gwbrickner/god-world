"""A stand-in for the model in a developer's own world: any answer that the schema allows, right away."""

import random

from godworld_brain.llm import LLM, MAX_TOKENS, Reply

TEXT = "Made up, because no real model is running."
CLOCK_TIME = "12:00"  # the only text with a pattern that answers have


class RandomLLM(LLM):
    """The same seed gives the same answers to the same questions."""

    def __init__(self, seed: int = 0) -> None:
        self._random = random.Random(seed)

    async def ask(
        self, messages: list[dict], schema: dict, max_tokens: int = MAX_TOKENS, can_wait: bool = False
    ) -> Reply:
        return Reply(self._make(schema))

    def _make(self, schema: dict) -> object:
        """Knows only the rules that the brain's answer schemas use."""
        if "const" in schema:
            return schema["const"]
        if "enum" in schema:
            return self._random.choice(schema["enum"])
        if "anyOf" in schema:
            return self._make(self._random.choice(schema["anyOf"]))
        match schema["type"]:
            case "object":
                return {name: self._make(schema["properties"][name]) for name in schema["required"]}
            case "array":
                return [self._make(schema["items"])]
            case "string":
                return CLOCK_TIME if "pattern" in schema else TEXT[: schema.get("maxLength")]
            case "integer":
                return schema["minimum"]
            case "boolean":
                return self._random.random() < 0.5
            case "null":
                return None
        raise ValueError(f"can't make up a {schema['type']}")
