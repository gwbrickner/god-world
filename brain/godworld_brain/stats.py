"""How the thought budget is spent: thoughts per real minute."""

import time
from collections import Counter, deque
from collections.abc import Callable

WINDOWS_MINUTES = (1, 10, 60)


class Stats:
    def __init__(self, clock: Callable[[], float] = time.monotonic) -> None:
        self._clock = clock
        self._started = clock()
        self._thoughts: deque[tuple[float, str, float | None]] = deque()  # when, status, LLM seconds
        self._prompts: deque[tuple[float, int, int]] = deque()  # when, tokens reused, tokens read
        self.dropped_by_kind: Counter = Counter()  # since the brain started, by trigger kind

    def add(self, status: str, llm_seconds: float | None = None, kind: str = "") -> None:
        """`status` as in action_response. No `llm_seconds` if the model wasn't asked. `kind` is the trigger's."""
        if status == "dropped":
            self.dropped_by_kind[kind] += 1
        self._thoughts.append((self._clock(), status, llm_seconds))
        self._forget_old()

    def add_prompt(self, reused: int, read: int) -> None:
        """How many of a prompt's tokens llama.cpp still had from the one before, and how many it had to read."""
        self._prompts.append((self._clock(), reused, read))
        self._forget_old()

    def report(self) -> dict:
        """Per window: counts, thoughts per minute, and the model's average seconds and prompt tokens."""
        self._forget_old()
        return {str(minutes): self._window(minutes) for minutes in WINDOWS_MINUTES}

    def _window(self, minutes: int) -> dict:
        now = self._clock()
        recent = [t for t in self._thoughts if t[0] > now - minutes * 60]
        counts = Counter(status for _, status, _ in recent)
        prompts = [p for p in self._prompts if p[0] > now - minutes * 60]
        seconds = [s for _, _, s in recent if s is not None]
        # A brain that just started hasn't had the whole window yet.
        minutes_so_far = min(minutes, max(1.0, (now - self._started) / 60))
        return {
            "done": counts["ok"],
            "dropped": counts["dropped"],
            "failed": counts["failed"],
            "thoughts_per_minute": round(counts["ok"] / minutes_so_far, 2),
            "average_llm_seconds": _average(seconds, 2),
            "average_prompt_tokens_reused": _average([reused for _, reused, _ in prompts], 0),
            "average_prompt_tokens_processed": _average([read for _, _, read in prompts], 0),
        }

    def _forget_old(self) -> None:
        oldest = self._clock() - max(WINDOWS_MINUTES) * 60
        for entries in (self._thoughts, self._prompts):
            while entries and entries[0][0] <= oldest:
                entries.popleft()


def _average(values: list, digits: int) -> float | None:
    return round(sum(values) / len(values), digits) if values else None
