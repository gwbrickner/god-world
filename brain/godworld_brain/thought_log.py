"""Writes down every thought, so that FakeLLM.from_log() can play them back.

One JSON object per line. When the file gets too big it becomes `<name>.1`, the
one before that `<name>.2` and so on, and the oldest is deleted.
"""

import json
import logging
from datetime import UTC, datetime
from logging.handlers import RotatingFileHandler
from pathlib import Path

from godworld_brain.llm import Failure, Reply

MAX_BYTES = 50_000_000  # placeholder
MAX_FILES = 5  # placeholder, with the one being written


class ThoughtLog:
    def __init__(self, path: Path, max_bytes: int = MAX_BYTES, max_files: int = MAX_FILES) -> None:
        path.parent.mkdir(parents=True, exist_ok=True)
        # Used for its files only. If one can't be written, it says so on stderr and the brain goes on.
        self._file = RotatingFileHandler(path, maxBytes=max_bytes, backupCount=max_files - 1, encoding="utf-8")

    def write(
        self, request: dict, messages: list[dict], reply: Reply, memories: dict[str, list[str]], reflection: str | None
    ) -> None:
        """`memories` (by villager id) and `reflection` are what's in the prompt, but not in the request."""
        is_failure = isinstance(reply.answer, Failure)
        entry = {
            "at": datetime.now(UTC).isoformat(timespec="milliseconds"),
            "request": request,
            "memories": memories,
            "reflection": reflection,
            "messages": messages,
            "raw": reply.raw,
            "answer": None if is_failure else reply.answer,
            "failure": reply.answer.reason if is_failure else None,
            "seconds": round(reply.seconds, 3),
            "timings": reply.timings,
        }
        line = json.dumps(entry)
        self._file.handle(logging.LogRecord("thoughts", logging.INFO, "", 0, line, None, None))

    def close(self) -> None:
        self._file.close()
