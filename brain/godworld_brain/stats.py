"""How the thought budget is spent: thoughts per real minute, and per villager and game day."""

import time
from collections import Counter, deque
from collections.abc import Callable
from dataclasses import dataclass

WINDOWS_MINUTES = (1, 10, 60)
DAYS = 3  # game days to keep, with today
DEPTHS = ("normal", "deep")


@dataclass(frozen=True)
class Thinker:
    """Whose thought it is, on which day of the world, and how deep."""

    villager_id: str
    day: int
    depth: str = "normal"


class Stats:
    def __init__(self, clock: Callable[[], float] = time.monotonic) -> None:
        self._clock = clock
        self._started = clock()
        self._thoughts: deque[tuple[float, str, float | None, str | None]] = deque()  # and LLM seconds, depth
        self._waits: deque[tuple[float, float]] = deque()  # when it got its turn, seconds in the queue
        self._prompts: deque[tuple[float, int, int]] = deque()  # when, tokens reused, tokens read
        self._days: dict[int, Counter[str]] = {}  # day -> villager id -> thoughts done

    def add(self, status: str, llm_seconds: float | None = None, thinker: Thinker | None = None) -> None:
        """`status` as in action_response. No `llm_seconds` if the model wasn't asked.

        `thinker` is None for what isn't a villager's thought, like reading a command.
        """
        self._thoughts.append((self._clock(), status, llm_seconds, thinker.depth if thinker else None))
        if thinker is not None and status == "ok":
            self._days.setdefault(thinker.day, Counter())[thinker.villager_id] += 1
            for day in sorted(self._days)[:-DAYS]:
                del self._days[day]
        self._forget_old()

    def add_wait(self, seconds: float) -> None:
        """How long something waited for its turn. What was dropped doesn't count."""
        self._waits.append((self._clock(), seconds))
        self._forget_old()

    def add_prompt(self, reused: int, read: int) -> None:
        """How many of a prompt's tokens llama.cpp still had from the one before, and how many it had to read."""
        self._prompts.append((self._clock(), reused, read))
        self._forget_old()

    def report(self) -> dict:
        """Per window: counts, thoughts per minute, and the model's average seconds and prompt tokens."""
        self._forget_old()
        return {str(minutes): self._window(minutes) for minutes in WINDOWS_MINUTES}

    def report_days(self) -> dict:
        """Per game day: the thoughts done by each villager who had any. The last day isn't over yet."""
        return {str(day): dict(sorted(self._days[day].items())) for day in sorted(self._days)}

    def _window(self, minutes: int) -> dict:
        now = self._clock()
        recent = [t for t in self._thoughts if t[0] > now - minutes * 60]
        counts = Counter(status for _, status, _, _ in recent)
        prompts = [p for p in self._prompts if p[0] > now - minutes * 60]
        waits = [seconds for when, seconds in self._waits if when > now - minutes * 60]
        seconds = [s for _, _, s, _ in recent if s is not None]
        # A brain that just started hasn't had the whole window yet.
        minutes_so_far = min(minutes, max(1.0, (now - self._started) / 60))
        return {
            "done": counts["ok"],
            "dropped": counts["dropped"],
            "failed": counts["failed"],
            "thoughts_per_minute": round(counts["ok"] / minutes_so_far, 2),
            "average_llm_seconds": _average(seconds, 2),
            "average_llm_seconds_by_depth": {
                depth: _average([s for _, _, s, d in recent if d == depth and s is not None], 2) for depth in DEPTHS
            },
            "average_wait_seconds": _average(waits, 2),
            "longest_wait_seconds": round(max(waits), 2) if waits else None,
            "average_prompt_tokens_reused": _average([reused for _, reused, _ in prompts], 0),
            "average_prompt_tokens_processed": _average([read for _, _, read in prompts], 0),
        }

    def _forget_old(self) -> None:
        oldest = self._clock() - max(WINDOWS_MINUTES) * 60
        for entries in (self._thoughts, self._waits, self._prompts):
            while entries and entries[0][0] <= oldest:
                entries.popleft()


def _average(values: list, digits: int) -> float | None:
    return round(sum(values) / len(values), digits) if values else None
