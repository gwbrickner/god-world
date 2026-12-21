"""A stand-in for the model, for tests. CI never calls a real one."""

import json
from collections.abc import Callable, Iterable
from dataclasses import dataclass

from godworld_brain.llm import Failure, check_answer


@dataclass(frozen=True)
class Asked:
    messages: list[dict]
    schema: dict


class FakeLLM:
    """Answers from a list, in order, or by calling a function with each question.

    Answers are checked against the schema like a real one's, so a script that
    doesn't fit gives a Failure.
    """

    def __init__(self, script: Iterable[dict | Failure] | Callable[[list[dict], dict], dict | Failure]) -> None:
        self.asked: list[Asked] = []
        self._script = script if callable(script) else iter(script)

    async def complete(self, messages: list[dict], schema: dict) -> dict | Failure:
        self.asked.append(Asked(messages, schema))
        if callable(self._script):
            answer = self._script(messages, schema)
        else:
            answer = next(self._script, None)
            assert answer is not None, f"the script has no answer number {len(self.asked)}"
        return answer if isinstance(answer, Failure) else check_answer(json.dumps(answer), schema)
