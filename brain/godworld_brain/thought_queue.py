"""Villager thoughts waiting for the model, the most important first."""

import asyncio
import contextlib
import itertools
import logging
import math
import time
from collections.abc import Awaitable, Callable
from dataclasses import dataclass

from godworld_brain import chat, content, letters, news, recaps, thoughts
from godworld_brain.config import DEFAULT_QUEUE_LIMIT
from godworld_brain.llm import LLM
from godworld_brain.minds import NO_MINDS, Minds
from godworld_brain.stats import Stats
from godworld_brain.thought_log import ThoughtLog

log = logging.getLogger(__name__)

# Trigger kinds, the most important first (docs/contracts/sim-brain.md).
PRIORITY = ("command", "emergency", "event", "morning_plan", "meeting", "evening_reflection", "idea")

# No thought of anybody's: work for the model when nothing else waits. It isn't in the stats.
WHEN_IDLE = "when idle"

# Kinds that wait in line with another. Someone is waiting for a recap, but nobody for the news.
AS_IMPORTANT_AS = {
    "recap": "command",
    chat.KIND: "command",
    "news": "evening_reflection",
    "letter": "evening_reflection",
}

# The others are a villager's own.
ABOUT_THE_VILLAGE = {"recap": recaps.think, "news": news.think}

# A villager's own too, but with a prompt and an answer of their own.
IN_THEIR_WORDS = {"letter": letters.think}


@dataclass(frozen=True)
class _Job:
    rank: int  # 0 = the most important
    number: int  # goes up with each job
    think: Callable[[], Awaitable[str]]
    drop: Callable[[], Awaitable[object]]
    kind: str = ""  # the trigger kind


class ThoughtQueue:
    """Everything that needs the model waits here, and gets it one at a time.

    While the god talks with a villager (#332), the model belongs to the two of them: only what's as important as a
    command gets a turn, until the talk is over or he's been quiet for a while. The rest waits, and nothing is dropped.
    """

    def __init__(
        self,
        llm: LLM,
        respond: Callable[[dict], Awaitable[object]],
        limit: int = DEFAULT_QUEUE_LIMIT,
        clock: Callable[[], float] = time.monotonic,
        stats: Stats | None = None,
        thought_log: ThoughtLog | None = None,
        chats: chat.Chats | None = None,
        quiet_seconds: float | None = None,
    ) -> None:
        """`quiet_seconds` is how long the others wait after each line of a chat."""
        self.stats = stats or Stats(clock)
        self._llm = llm
        self._thought_log = thought_log
        self._respond = respond
        self._limit = limit
        self._clock = clock
        self._waiting: list[_Job] = []
        self._numbers = itertools.count()
        self._has_work = asyncio.Event()
        self._chats = chats or chat.Chats()
        self._quiet_seconds = content.load_chat_quiet_seconds() if quiet_seconds is None else quiet_seconds
        self._held_until = -math.inf  # the others wait until then
        self._running: tuple[_Job, asyncio.Task] | None = None
        self._can_stop = False  # the running thought hasn't answered yet

    def __len__(self) -> int:
        """Jobs waiting, without the one being thought about."""
        return len(self._waiting)

    async def add(self, request: dict, minds: Minds = NO_MINDS) -> None:
        """Queues a thought_request, which is answered exactly once through `respond`."""

        async def think() -> str:
            return await self._think(request, minds)

        async def drop() -> None:
            await self._respond(thoughts.dropped(request))

        kind = request["trigger"]["kind"]
        if kind == chat.KIND:
            self._hold()
        await self.put(kind, think, drop)

    async def put(self, kind: str, think: Callable[[], Awaitable[str]], drop: Callable[[], Awaitable[object]]) -> None:
        """Queues a job as important as that trigger kind.

        `think` calls the model once and returns "ok" or "failed". When there's one
        job too many, the least important, oldest first, gets its `drop` called instead.
        """
        rank = PRIORITY.index(AS_IMPORTANT_AS.get(kind, kind))
        self._waiting.append(_Job(rank, next(self._numbers), think, drop, kind))
        self._has_work.set()
        while not self._is_held():  # after a long talk with the god there can be a lot too many
            others = [job for job in self._waiting if job.kind != chat.KIND]
            if len(others) <= self._limit:
                break
            least = min(others, key=lambda job: (-job.rank, job.number))
            self._waiting.remove(least)
            self.stats.add("dropped", kind=least.kind)
            await least.drop()

    def put_when_idle(self, work: Callable[[], Awaitable[str]]) -> None:
        """Queues something for the model that everything else goes before."""

        async def drop() -> None:
            pass

        self._waiting.append(_Job(len(PRIORITY), next(self._numbers), work, drop, WHEN_IDLE))
        self._has_work.set()

    def clear(self) -> None:
        """Drops everything that's waiting, with nobody left to tell."""
        for job in self._waiting:
            self.stats.add("dropped", kind=job.kind)
        if self._waiting:
            log.info("dropped %d waiting thoughts", len(self._waiting))
        self._waiting.clear()
        self._let_go()

    def _hold(self) -> None:
        """The others wait. One that's being thought about right now stops, and has its turn later."""
        self._held_until = self._clock() + self._quiet_seconds
        if self._running is not None and self._running[0].rank > 0 and self._can_stop:
            self._running[1].cancel()

    def _let_go(self) -> None:
        self._held_until = -math.inf
        self._has_work.set()

    def _is_held(self) -> bool:
        return self._clock() < self._held_until

    async def _next(self) -> _Job:
        while True:
            is_held = self._is_held()
            ready = [job for job in self._waiting if job.rank == 0 or not is_held]
            if ready:
                return min(ready, key=lambda job: (job.rank, job.number))
            self._has_work.clear()
            # Something new, or he's been quiet for long enough.
            with contextlib.suppress(TimeoutError):
                await asyncio.wait_for(self._has_work.wait(), self._held_until - self._clock() if is_held else None)

    async def run(self) -> None:
        """Thinks, one job at a time, until cancelled."""
        while True:
            first = await self._next()
            self._waiting.remove(first)
            started = self._clock()
            self._can_stop = first.rank > 0
            thinking = asyncio.ensure_future(first.think())
            self._running = (first, thinking)
            try:
                await asyncio.wait({thinking})
            finally:
                self._running = None
                if not thinking.done():  # the brain is closing
                    thinking.cancel()
                    with contextlib.suppress(asyncio.CancelledError):
                        await thinking
            if thinking.cancelled():
                self._waiting.append(first)  # its number is still the old one
                continue
            if first.kind != WHEN_IDLE:
                self.stats.add(thinking.result(), self._clock() - started)

    async def _think(self, request: dict, minds: Minds) -> str:
        try:
            kind = request["trigger"]["kind"]
            think = (
                self._chats.think
                if kind == chat.KIND
                else (ABOUT_THE_VILLAGE | IN_THEIR_WORDS).get(kind, thoughts.think)
            )
            response = await think(request, self._llm, self._thought_log, minds)
        except Exception:
            # One bad thought mustn't stop all the others.
            log.exception("bug: couldn't think about %s", request["request_id"])
            response = thoughts.failed(request, "the brain hit a bug")
        self._can_stop = False
        await self._respond(response)
        if request.get("chat", {}).get("ended"):
            self._let_go()
        return response["status"]
