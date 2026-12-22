"""A stand-in for the model, for tests. CI never calls a real one."""

import json
from collections.abc import Callable, Iterable
from dataclasses import dataclass
from pathlib import Path

from godworld_brain.llm import LLM, MAX_TOKENS, Failure, Reply, check_answer


@dataclass(frozen=True)
class Asked:
    messages: list[dict]
    schema: dict
    max_tokens: int = MAX_TOKENS


class FakeLLM(LLM):
    """Answers from a list, in order, or by calling a function with each question.

    Answers are checked against the schema like a real one's, so a script that
    doesn't fit gives a Failure.
    """

    def __init__(self, script: Iterable[dict | Failure] | Callable[[list[dict], dict], dict | Failure]) -> None:
        self.asked: list[Asked] = []
        self._script = script if callable(script) else iter(script)

    @classmethod
    def from_log(cls, path: Path) -> "FakeLLM":
        """Gives the answers in a thought log (see thought_log.py), in the same order.

        It has to be asked the same things. A different prompt is an error, because
        its recorded answer would belong to something else.
        """
        with path.open(encoding="utf-8") as lines:
            entries = iter([json.loads(line) for line in lines])

        def play(messages: list[dict], schema: dict) -> dict | Failure:
            entry = next(entries, None)
            assert entry is not None, f"{path} has no more thoughts"
            request = entry["request"]
            name = request.get("request_id") or request["command_id"]
            assert messages == entry["messages"], f"the next thought in {path} is {name}, which had another prompt"
            return entry["answer"] if entry["failure"] is None else Failure(entry["failure"])

        return cls(play)

    async def ask(
        self, messages: list[dict], schema: dict, max_tokens: int = MAX_TOKENS, can_wait: bool = False
    ) -> Reply:
        self.asked.append(Asked(messages, schema, max_tokens))
        if callable(self._script):
            answer = self._script(messages, schema)
        else:
            answer = next(self._script, None)
            assert answer is not None, f"the script has no answer number {len(self.asked)}"
        if isinstance(answer, Failure):
            return Reply(answer)
        raw = json.dumps(answer)
        return Reply(check_answer(raw, schema), raw)
