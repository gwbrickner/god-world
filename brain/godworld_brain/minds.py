"""What a thought reads from and writes to the villagers' memories."""

import logging
import sqlite3
from collections.abc import Callable

from godworld_brain.memory import TALK_RULES, MemoryStore

log = logging.getLogger(__name__)


class Minds:
    """Nobody remembers anything. StoredMinds has the real memories."""

    def memories(self, villager_id: str, kind: str) -> list[str]:
        """The ones for a thought with that trigger kind."""
        return []

    def reflection(self, villager_id: str) -> str | None:
        """What they thought about their last day, at its end."""
        return None

    def keep_reflection(self, villager_id: str, text: str) -> None:
        """Remembers how they saw their day."""


NO_MINDS = Minds()


class StoredMinds(Minds):
    """Minds as of one thought_request. If the disk fails, they think on without their memories."""

    def __init__(self, store: MemoryStore, world_id: str, tick: int, is_over: Callable[[], bool]) -> None:
        """`is_over` says whether the sim that asked has left. It may come back from an older save."""
        self._store = store
        self._world_id = world_id
        self._tick = tick
        self._is_over = is_over

    def memories(self, villager_id: str, kind: str) -> list[str]:
        try:
            if kind == "evening_reflection":
                memories = self._store.last_day(self._world_id, villager_id, self._tick)
            else:
                rules = TALK_RULES if kind == "meeting" else None
                memories = self._store.for_prompt(self._world_id, villager_id, rules)
        except sqlite3.Error:
            log.exception("couldn't read what %s remembers", villager_id)
            return []
        return [memory.text for memory in memories]

    def reflection(self, villager_id: str) -> str | None:
        try:
            return self._store.last_reflection(self._world_id, villager_id)
        except sqlite3.Error:
            log.exception("couldn't read the last reflection of %s", villager_id)
            return None

    def keep_reflection(self, villager_id: str, text: str) -> None:
        if self._is_over():
            return
        try:
            self._store.add_reflection(self._world_id, villager_id, text, self._tick)
        except sqlite3.Error:
            log.exception("couldn't store the reflection of %s", villager_id)
