"""Villager thoughts waiting for the model, the most important first."""

import asyncio
import itertools
import logging
import time
from collections.abc import Awaitable, Callable
from dataclasses import dataclass

from godworld_brain import news, recaps, thoughts
from godworld_brain.config import DEFAULT_QUEUE_LIMIT
from godworld_brain.llm import LLM
from godworld_brain.minds import NO_MINDS, Minds
from godworld_brain.stats import Stats
from godworld_brain.thought_log import ThoughtLog

log = logging.getLogger(__name__)

# Trigger kinds, the most important first (docs/contracts/sim-brain.md).
PRIORITY = ("command", "emergency", "event", "morning_plan", "meeting", "evening_reflection", "idea")

# Kinds that wait in line with another. Someone is waiting for a recap, but nobody for the news.
AS_IMPORTANT_AS = {"recap": "command", "news": "evening_reflection"}

# The others are a villager's own.
ABOUT_THE_VILLAGE = {"recap": recaps.think, "news": news.think}


@dataclass(frozen=True)
class _Job:
    rank: int  # 0 = the most important
    number: int  # goes up with each job
    think: Callable[[], Awaitable[str]]
    drop: Callable[[], Awaitable[object]]
    kind: str = ""  # the trigger kind


class ThoughtQueue:
    """Everything that needs the model waits here, and gets it one at a time."""

    def __init__(
        self,
        llm: LLM,
        respond: Callable[[dict], Awaitable[object]],
        limit: int = DEFAULT_QUEUE_LIMIT,
        clock: Callable[[], float] = time.monotonic,
        stats: Stats | None = None,
        thought_log: ThoughtLog | None = None,
    ) -> None:
        self.stats = stats or Stats(clock)
        self._llm = llm
        self._thought_log = thought_log
        self._respond = respond
        self._limit = limit
        self._clock = clock
        self._waiting: list[_Job] = []
        self._numbers = itertools.count()
        self._has_work = asyncio.Event()

    def __len__(self) -> int:
        """Jobs waiting, without the one being thought about."""
        return len(self._waiting)

    async def add(self, request: dict, minds: Minds = NO_MINDS) -> None:
        """Queues a thought_request, which is answered exactly once through `respond`."""

        async def think() -> str:
            return await self._think(request, minds)

        async def drop() -> None:
            await self._respond(thoughts.dropped(request))

        await self.put(request["trigger"]["kind"], think, drop)

    async def put(self, kind: str, think: Callable[[], Awaitable[str]], drop: Callable[[], Awaitable[object]]) -> None:
        """Queues a job as important as that trigger kind.

        `think` calls the model once and returns "ok" or "failed". When there's one
        job too many, the least important, oldest first, gets its `drop` called instead.
        """
        rank = PRIORITY.index(AS_IMPORTANT_AS.get(kind, kind))
        self._waiting.append(_Job(rank, next(self._numbers), think, drop, kind))
        self._has_work.set()
        if len(self._waiting) > self._limit:
            least = min(self._waiting, key=lambda job: (-job.rank, job.number))
            self._waiting.remove(least)
            self.stats.add("dropped", kind=least.kind)
            await least.drop()

    def clear(self) -> None:
        """Drops everything that's waiting, with nobody left to tell."""
        for job in self._waiting:
            self.stats.add("dropped", kind=job.kind)
        if self._waiting:
            log.info("dropped %d waiting thoughts", len(self._waiting))
        self._waiting.clear()

    async def run(self) -> None:
        """Thinks, one job at a time, until cancelled."""
        while True:
            while not self._waiting:
                self._has_work.clear()
                await self._has_work.wait()
            first = min(self._waiting, key=lambda job: (job.rank, job.number))
            self._waiting.remove(first)
            started = self._clock()
            status = await first.think()
            self.stats.add(status, self._clock() - started)

    async def _think(self, request: dict, minds: Minds) -> str:
        try:
            think = ABOUT_THE_VILLAGE.get(request["trigger"]["kind"], thoughts.think)
            response = await think(request, self._llm, self._thought_log, minds)
        except Exception:
            # One bad thought mustn't stop all the others.
            log.exception("bug: couldn't think about %s", request["request_id"])
            response = thoughts.failed(request, "the brain hit a bug")
        await self._respond(response)
        return response["status"]
