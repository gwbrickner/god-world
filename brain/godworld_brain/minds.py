"""What a thought reads from and writes to the villagers' memories."""

import logging
import sqlite3
from collections.abc import Callable

from godworld_brain.memory import DAY, Memory, MemoryStore

log = logging.getLogger(__name__)

DEFAULT_MEMORIES = 5  # in a mind_reply (sim-brain.md)

MAX_REFLECTIONS = 8  # in one prompt. A placeholder.


class Minds:
    """Nobody remembers anything. StoredMinds has the real memories."""

    def memories(self, villager_id: str, kind: str, factor: int = 1) -> list[str]:
        """The ones for a thought with that trigger kind. A deep one gets `factor` times as many."""
        return []

    def to_tell(self, villager_id: str, partner_id: str) -> list[Memory]:
        """What they'd bring up in a talk with that partner, the best first."""
        return [Memory("", 0, "did", text, 0.0) for text in self.memories(villager_id, "meeting")]

    def is_from_today(self, memory: Memory) -> bool:
        """In the last 24 hours."""
        return True

    def keep_told(self, villager_id: str, partner_id: str, memories: list[Memory]) -> None:
        """Remembers that these came up, so that they don't tell that partner twice."""

    def reflection(self, villager_id: str) -> str | None:
        """What they thought about their last day, at its end."""
        return None

    def reflections_since(self, tick: int, villager_ids: list[str]) -> list[tuple[str, str]]:
        """The newest few of these villagers from after a tick, oldest first: whose it is, and the text."""
        return []

    def last_days(self, villager_id: str, days: int) -> list[str]:
        """How they saw each of their last days, oldest first."""
        return []

    def keep_reflection(self, villager_id: str, text: str) -> None:
        """Remembers how they saw their day."""

    def keep_thought(self, villager_id: str, text: str) -> None:
        """Remembers why they chose what they just did."""


NO_MINDS = Minds()


class StoredMinds(Minds):
    """Minds as of one thought_request. If the disk fails, they think on without their memories."""

    def __init__(self, store: MemoryStore, world_id: str, tick: int, is_over: Callable[[], bool]) -> None:
        """`is_over` says whether the sim that asked has left. It may come back from an older save."""
        self._store = store
        self._world_id = world_id
        self._tick = tick
        self._is_over = is_over

    def memories(self, villager_id: str, kind: str, factor: int = 1) -> list[str]:
        try:
            if kind == "evening_reflection":
                memories = self._store.last_day(self._world_id, villager_id, self._tick)
            else:
                memories = self._store.for_prompt(self._world_id, villager_id, None, factor)
        except sqlite3.Error:
            log.exception("couldn't read what %s remembers", villager_id)
            return []
        return [memory.text for memory in memories]

    def reflection(self, villager_id: str) -> str | None:
        try:
            last = self._store.last_reflection(self._world_id, villager_id)
        except sqlite3.Error:
            log.exception("couldn't read the last reflection of %s", villager_id)
            return None
        return last[1] if last else None

    def reflections_since(self, tick: int, villager_ids: list[str]) -> list[tuple[str, str]]:
        try:
            return self._store.reflections_since(self._world_id, tick, villager_ids, MAX_REFLECTIONS)
        except sqlite3.Error:
            log.exception("couldn't read the reflections since tick %d", tick)
            return []

    def to_tell(self, villager_id: str, partner_id: str) -> list[Memory]:
        try:
            return self._store.for_talk(self._world_id, villager_id, partner_id, self._tick)
        except sqlite3.Error:
            log.exception("couldn't read what %s could tell", villager_id)
            return []

    def is_from_today(self, memory: Memory) -> bool:
        return memory.tick > self._tick - DAY

    def keep_told(self, villager_id: str, partner_id: str, memories: list[Memory]) -> None:
        if self._is_over() or not memories:
            return
        try:
            self._store.keep_told(self._world_id, villager_id, partner_id, [m.event_id for m in memories])
        except sqlite3.Error:
            log.exception("couldn't store what %s told", villager_id)

    def last_days(self, villager_id: str, days: int) -> list[str]:
        since = self._tick - days * DAY
        return [text for _, text in self.reflections_since(since, [villager_id])]

    def keep_reflection(self, villager_id: str, text: str) -> None:
        if self._is_over():
            return
        try:
            self._store.add_reflection(self._world_id, villager_id, text, self._tick)
        except sqlite3.Error:
            log.exception("couldn't store the reflection of %s", villager_id)

    def keep_thought(self, villager_id: str, text: str) -> None:
        if self._is_over():
            return
        try:
            self._store.keep_thought(self._world_id, villager_id, text, self._tick)
        except sqlite3.Error:
            log.exception("couldn't store the thought of %s", villager_id)


def describe_mind(store: MemoryStore, world_id: str, request: dict) -> dict:
    """The mind_reply to a mind_request. It says as much as it can read."""
    villager_id = request["villager_id"]
    reply = {"re": request["request_id"], "villager_id": villager_id, "memories": []}
    try:
        newest = store.newest(world_id, villager_id, request.get("max_memories", DEFAULT_MEMORIES))
        reply["memories"] = [{"tick": memory.tick, "text": memory.text} for memory in newest]
        thought = store.last_thought(world_id, villager_id)
        if thought is not None:
            reply["thought"] = thought
        reflection = store.last_reflection(world_id, villager_id)
        if reflection is not None:
            reply["reflection"] = {"tick": reflection[0], "text": reflection[1]}
    except sqlite3.Error:
        log.exception("couldn't read the mind of %s", villager_id)
    return reply
