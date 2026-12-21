"""Villager thoughts waiting for the model, the most important first."""

import asyncio
import itertools
import logging
import time
from collections.abc import Awaitable, Callable
from dataclasses import dataclass

from godworld_brain import thoughts
from godworld_brain.config import DEFAULT_QUEUE_LIMIT
from godworld_brain.llm import LLM
from godworld_brain.minds import NO_MINDS, Minds
from godworld_brain.stats import Stats, Thinker
from godworld_brain.thought_log import ThoughtLog

log = logging.getLogger(__name__)

# Trigger kinds, the most important first (docs/contracts/sim-brain.md).
PRIORITY = ("command", "emergency", "event", "morning_plan", "meeting", "evening_reflection", "idea")


@dataclass(frozen=True)
class _Job:
    rank: int  # 0 = the most important
    number: int  # goes up with each job
    think: Callable[[], Awaitable[str]]
    drop: Callable[[], Awaitable[object]]
    thinker: Thinker | None
    since: float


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

    async def add(self, request: dict, minds: Minds = NO_MINDS, day: int = 1) -> None:
        """Queues a thought_request, which is answered exactly once through `respond`. `day` is for the stats."""

        async def think() -> str:
            return await self._think(request, minds)

        async def drop() -> None:
            await self._respond(thoughts.dropped(request))

        villager = request.get("villager")  # some thoughts are about the whole village
        thinker = Thinker(villager["id"], day, request.get("depth", "normal")) if villager else None
        await self.put(request["trigger"]["kind"], think, drop, thinker)

    async def put(
        self,
        kind: str,
        think: Callable[[], Awaitable[str]],
        drop: Callable[[], Awaitable[object]],
        thinker: Thinker | None = None,
    ) -> None:
        """Queues a job as important as that trigger kind.

        `think` calls the model once and returns "ok" or "failed". When there's one
        job too many, the least important, oldest first, gets its `drop` called instead.
        """
        self._waiting.append(_Job(PRIORITY.index(kind), next(self._numbers), think, drop, thinker, self._clock()))
        self._has_work.set()
        if len(self._waiting) > self._limit:
            least = min(self._waiting, key=lambda job: (-job.rank, job.number))
            self._waiting.remove(least)
            self.stats.add("dropped")
            await least.drop()

    def clear(self) -> None:
        """Drops everything that's waiting, with nobody left to tell."""
        for _ in self._waiting:
            self.stats.add("dropped")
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
            self.stats.add_wait(started - first.since)
            status = await first.think()
            self.stats.add(status, self._clock() - started, first.thinker)

    async def _think(self, request: dict, minds: Minds) -> str:
        try:
            response = await thoughts.think(request, self._llm, self._thought_log, minds)
        except Exception:
            # One bad thought mustn't stop all the others.
            log.exception("bug: couldn't think about %s", request["request_id"])
            response = thoughts.failed(request, "the brain hit a bug")
        await self._respond(response)
        return response["status"]
