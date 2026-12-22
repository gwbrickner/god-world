"""What villagers remember, in SQLite. Each world has its own memories.

All ages are in game ticks, so memories fade as fast as the world runs.
"""

import json
import logging
import sqlite3
from dataclasses import dataclass, replace
from pathlib import Path

log = logging.getLogger(__name__)

SCHEMA_VERSION = 2

DAY = 1440  # ticks

# The most that goes in an evening's look back on the day. Placeholders.
MAX_DAY = 20
MAX_DAY_CHARACTERS = 1200

TABLES = """
CREATE TABLE memories (
    world_id TEXT NOT NULL,
    villager_id TEXT NOT NULL,
    event_id TEXT NOT NULL,
    tick INTEGER NOT NULL,
    kind TEXT NOT NULL,
    text TEXT NOT NULL,
    importance REAL NOT NULL,
    PRIMARY KEY (world_id, villager_id, event_id)
);
CREATE INDEX memories_by_tick ON memories (world_id, villager_id, tick);
CREATE TABLE memory_related (
    world_id TEXT NOT NULL,
    villager_id TEXT NOT NULL,
    event_id TEXT NOT NULL,
    related_id TEXT NOT NULL,
    PRIMARY KEY (world_id, villager_id, event_id, related_id),
    FOREIGN KEY (world_id, villager_id, event_id) REFERENCES memories ON DELETE CASCADE
);
CREATE TABLE reflections (
    world_id TEXT NOT NULL,
    villager_id TEXT NOT NULL,
    tick INTEGER NOT NULL,
    text TEXT NOT NULL,
    PRIMARY KEY (world_id, villager_id, tick)
);
"""

# New in version 2. Only the latest thought of each villager.
THOUGHTS = """
CREATE TABLE thoughts (
    world_id TEXT NOT NULL,
    villager_id TEXT NOT NULL,
    tick INTEGER NOT NULL,
    text TEXT NOT NULL,
    PRIMARY KEY (world_id, villager_id)
);
"""


@dataclass(frozen=True)
class MemoryRules:
    """Placeholders, until Graeson or lead tunes them."""

    newest: int = 5  # how many of the newest go in a prompt
    most_important: int = 3  # and how many of the others that matter most
    max_characters: int = 1000  # of all their texts together
    fades_below: float = 0.5  # importance under this is forgotten in time
    fades_after_ticks: int = 7 * 1440


# A talk has two people's memories in its prompt, so each gets fewer. Placeholders too.
TALK_RULES = MemoryRules(newest=2, most_important=1, max_characters=300)


@dataclass(frozen=True)
class Memory:
    event_id: str
    tick: int
    kind: str
    text: str
    importance: float
    related_ids: tuple[str, ...] = ()


class MemoryStore:
    def __init__(self, path: Path, rules: MemoryRules | None = None) -> None:
        self._rules = rules or MemoryRules()
        path.parent.mkdir(parents=True, exist_ok=True)
        self._db = sqlite3.connect(path)
        self._db.execute("PRAGMA foreign_keys = ON")
        version = self._db.execute("PRAGMA user_version").fetchone()[0]
        missing = {0: TABLES + THOUGHTS, 1: THOUGHTS}
        if version in missing:
            self._db.executescript(f"BEGIN; {missing[version]} PRAGMA user_version = {SCHEMA_VERSION}; COMMIT;")
        elif version != SCHEMA_VERSION:
            self._db.close()
            raise RuntimeError(f"{path} has memory version {version}, and this brain reads {SCHEMA_VERSION}")

    def close(self) -> None:
        self._db.close()

    def roll_back(self, world_id: str, tick: int) -> int:
        """Forgets what happened after `tick`, which the world no longer remembers either. Returns how much."""
        with self._db:
            count = 0
            for table in ("memories", "reflections", "thoughts"):
                count += self._db.execute(
                    f"DELETE FROM {table} WHERE world_id = ? AND tick > ?", (world_id, tick)
                ).rowcount
        return count

    def add_event(self, world_id: str, event: dict, tick: int) -> None:
        """Stores a memory_event for everyone who remembers it. The same event again changes nothing."""
        with self._db:
            for villager_id in event["villager_ids"]:
                key = (world_id, villager_id, event["event_id"])
                added = self._db.execute(
                    "INSERT OR IGNORE INTO memories VALUES (?, ?, ?, ?, ?, ?, ?)",
                    (*key, tick, event["kind"], event["text"], event["importance"]),
                ).rowcount
                if not added:
                    log.warning("%s already remembers %s", villager_id, event["event_id"])
                    continue
                self._db.executemany(
                    "INSERT OR IGNORE INTO memory_related VALUES (?, ?, ?, ?)",
                    [(*key, related) for related in event.get("related_ids", [])],
                )
            self._db.execute(
                "DELETE FROM memories WHERE world_id = ? AND importance < ? AND tick < ?",
                (world_id, self._rules.fades_below, tick - self._rules.fades_after_ticks),
            )

    def add_reflection(self, world_id: str, villager_id: str, text: str, tick: int) -> None:
        with self._db:
            self._db.execute(
                "INSERT OR REPLACE INTO reflections VALUES (?, ?, ?, ?)", (world_id, villager_id, tick, text)
            )

    def keep_thought(self, world_id: str, villager_id: str, text: str, tick: int) -> None:
        """Instead of the one before."""
        with self._db:
            self._db.execute("INSERT OR REPLACE INTO thoughts VALUES (?, ?, ?, ?)", (world_id, villager_id, tick, text))

    def last_thought(self, world_id: str, villager_id: str) -> str | None:
        row = self._db.execute(
            "SELECT text FROM thoughts WHERE world_id = ? AND villager_id = ?", (world_id, villager_id)
        ).fetchone()
        return row[0] if row else None

    def last_reflection(self, world_id: str, villager_id: str) -> tuple[int, str] | None:
        """Its tick and text."""
        return self._db.execute(
            "SELECT tick, text FROM reflections WHERE world_id = ? AND villager_id = ? ORDER BY tick DESC LIMIT 1",
            (world_id, villager_id),
        ).fetchone()

    def reflections_since(self, world_id: str, tick: int, villager_ids: list[str], count: int) -> list[tuple[str, str]]:
        """The newest `count` of these villagers from after `tick`, oldest first, each with whose it is."""
        rows = self._db.execute(
            "SELECT villager_id, text FROM reflections WHERE world_id = ? AND tick > ?"
            " AND villager_id IN (SELECT value FROM json_each(?)) ORDER BY tick DESC, rowid DESC LIMIT ?",
            (world_id, tick, json.dumps(villager_ids), count),
        ).fetchall()
        return rows[::-1]

    def newest(self, world_id: str, villager_id: str, count: int) -> list[Memory]:
        """Newest first."""
        return self._select(world_id, villager_id, "tick DESC, rowid DESC", count)

    def for_prompt(
        self, world_id: str, villager_id: str, rules: MemoryRules | None = None, factor: int = 1
    ) -> list[Memory]:
        """The newest few and the most important of the rest, newest first. `factor` times as many as usual.

        If they don't all fit, the important ones go first and long ones are skipped.
        """
        rules = rules or self._rules
        rules = replace(
            rules,
            newest=rules.newest * factor,
            most_important=rules.most_important * factor,
            max_characters=rules.max_characters * factor,
        )
        newest = self.newest(world_id, villager_id, rules.newest)
        ranked = self._select(
            world_id, villager_id, "importance DESC, tick DESC, rowid DESC", rules.newest + rules.most_important
        )
        important = [m for m in ranked if m not in newest][: rules.most_important]
        picked, room = [], rules.max_characters
        for memory in important + newest:
            if len(memory.text) <= room:
                picked.append(memory)
                room -= len(memory.text)
        order = {m.event_id: i for i, m in enumerate(newest + sorted(important, key=lambda m: -m.tick))}
        return sorted(picked, key=lambda m: order[m.event_id])

    def last_day(self, world_id: str, villager_id: str, tick: int) -> list[Memory]:
        """What happened in the 24 hours up to `tick`, in order. If it's too much, what matters least is left out."""
        ranked = self._select(world_id, villager_id, "importance DESC, tick DESC, rowid DESC", MAX_DAY, tick - DAY)
        picked, room = [], MAX_DAY_CHARACTERS
        for memory in ranked:
            if len(memory.text) <= room:
                picked.append(memory)
                room -= len(memory.text)
        return sorted(picked, key=lambda m: m.tick)

    def _select(self, world_id: str, villager_id: str, order: str, count: int, after_tick: int = -1) -> list[Memory]:
        rows = self._db.execute(
            "SELECT event_id, tick, kind, text, importance FROM memories"
            f" WHERE world_id = ? AND villager_id = ? AND tick > ? ORDER BY {order} LIMIT ?",
            (world_id, villager_id, after_tick, count),
        ).fetchall()
        return [Memory(*row, self._related(world_id, villager_id, row[0])) for row in rows]

    def _related(self, world_id: str, villager_id: str, event_id: str) -> tuple[str, ...]:
        rows = self._db.execute(
            "SELECT related_id FROM memory_related"
            " WHERE world_id = ? AND villager_id = ? AND event_id = ? ORDER BY rowid",
            (world_id, villager_id, event_id),
        )
        return tuple(row[0] for row in rows)
