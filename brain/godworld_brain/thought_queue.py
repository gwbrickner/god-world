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
from godworld_brain.stats import Stats

log = logging.getLogger(__name__)

# Trigger kinds, the most important first (docs/contracts/sim-brain.md).
PRIORITY = ("command", "emergency", "event", "morning_plan", "meeting", "evening_reflection")


@dataclass(frozen=True)
class _Waiting:
    rank: int  # 0 = the most important
    number: int  # goes up with each request
    request: dict


class ThoughtQueue:
    """Answers each thought_request exactly once, through `respond`."""

    def __init__(
        self,
        llm: LLM,
        respond: Callable[[dict], Awaitable[object]],
        limit: int = DEFAULT_QUEUE_LIMIT,
        clock: Callable[[], float] = time.monotonic,
    ) -> None:
        self.stats = Stats(clock)
        self._llm = llm
        self._respond = respond
        self._limit = limit
        self._clock = clock
        self._waiting: list[_Waiting] = []
        self._numbers = itertools.count()
        self._has_work = asyncio.Event()

    def __len__(self) -> int:
        """Requests waiting, without the one being thought about."""
        return len(self._waiting)

    async def add(self, request: dict) -> None:
        """Queues a request. When that's one too many, the least important is dropped, the oldest first."""
        rank = PRIORITY.index(request["trigger"]["kind"])
        self._waiting.append(_Waiting(rank, next(self._numbers), request))
        self._has_work.set()
        if len(self._waiting) > self._limit:
            least = min(self._waiting, key=lambda w: (-w.rank, w.number))
            self._waiting.remove(least)
            self.stats.add("dropped")
            await self._respond(thoughts.dropped(least.request))

    def clear(self) -> None:
        """Drops everything that's waiting, with nobody left to tell."""
        for _ in self._waiting:
            self.stats.add("dropped")
        if self._waiting:
            log.info("dropped %d waiting thoughts", len(self._waiting))
        self._waiting.clear()

    async def run(self) -> None:
        """Thinks, one request at a time, until cancelled."""
        while True:
            while not self._waiting:
                self._has_work.clear()
                await self._has_work.wait()
            first = min(self._waiting, key=lambda w: (w.rank, w.number))
            self._waiting.remove(first)
            await self._think(first.request)

    async def _think(self, request: dict) -> None:
        started = self._clock()
        try:
            response = await thoughts.think(request, self._llm)
        except Exception:
            # One bad thought mustn't stop all the others.
            log.exception("bug: couldn't think about %s", request["request_id"])
            response = thoughts.failed(request, "the brain hit a bug")
        self.stats.add(response["status"], self._clock() - started)
        await self._respond(response)
