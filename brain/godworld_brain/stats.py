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

    def add(self, status: str, llm_seconds: float | None = None) -> None:
        """`status` as in action_response. No `llm_seconds` if the model wasn't asked."""
        self._thoughts.append((self._clock(), status, llm_seconds))
        self._forget_old()

    def report(self) -> dict:
        """Per window: counts, thoughts per minute and the model's average seconds."""
        self._forget_old()
        return {str(minutes): self._window(minutes) for minutes in WINDOWS_MINUTES}

    def _window(self, minutes: int) -> dict:
        now = self._clock()
        recent = [t for t in self._thoughts if t[0] > now - minutes * 60]
        counts = Counter(status for _, status, _ in recent)
        seconds = [s for _, _, s in recent if s is not None]
        # A brain that just started hasn't had the whole window yet.
        minutes_so_far = min(minutes, max(1.0, (now - self._started) / 60))
        return {
            "done": counts["ok"],
            "dropped": counts["dropped"],
            "failed": counts["failed"],
            "thoughts_per_minute": round(counts["ok"] / minutes_so_far, 2),
            "average_llm_seconds": round(sum(seconds) / len(seconds), 2) if seconds else None,
        }

    def _forget_old(self) -> None:
        oldest = self._clock() - max(WINDOWS_MINUTES) * 60
        while self._thoughts and self._thoughts[0][0] <= oldest:
            self._thoughts.popleft()
