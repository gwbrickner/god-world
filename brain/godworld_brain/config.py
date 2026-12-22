"""Settings from the command line, or else the environment, or else the defaults."""

import argparse
import os
from collections.abc import Mapping, Sequence
from dataclasses import dataclass, field
from pathlib import Path

from godworld_brain.llm import DEFAULT_PATIENT_SECONDS, DEFAULT_TIMEOUT_SECONDS
from godworld_brain.memory import MemoryRules

DEFAULT_HOST = "127.0.0.1"
DEFAULT_PORT = 8765
DEFAULT_LLAMA_URL = "http://127.0.0.1:8080"
DEFAULT_QUEUE_LIMIT = 20  # placeholder


def _data_folder() -> Path:
    """The user's own, so that nothing ends up in the repo."""
    return Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "godworld"


def default_memory_db() -> Path:
    return _data_folder() / "memory.sqlite"


def default_thought_log() -> Path:
    return _data_folder() / "thoughts.jsonl"


@dataclass(frozen=True)
class Config:
    host: str = DEFAULT_HOST
    port: int = DEFAULT_PORT
    llama_url: str = DEFAULT_LLAMA_URL
    queue_limit: int = DEFAULT_QUEUE_LIMIT
    timeout: float = DEFAULT_TIMEOUT_SECONDS
    patient_timeout: float = DEFAULT_PATIENT_SECONDS
    memory_db: Path = field(default_factory=default_memory_db)
    memory_rules: MemoryRules = MemoryRules()
    thought_log: Path = field(default_factory=default_thought_log)
    fake_llm: bool = False


def load(args: Sequence[str], env: Mapping[str, str]) -> Config:
    parser = argparse.ArgumentParser(
        prog="python -m godworld_brain",
        description="The god-world brain service.",
        formatter_class=argparse.ArgumentDefaultsHelpFormatter,
    )
    # argparse runs a default that's text through `type`, so a bad variable fails too.
    parser.add_argument(
        "--host",
        default=env.get("GODWORLD_BRAIN_HOST", DEFAULT_HOST),
        help="address to listen on (GODWORLD_BRAIN_HOST)",
    )
    parser.add_argument(
        "--port",
        type=_port,
        default=env.get("GODWORLD_BRAIN_PORT", str(DEFAULT_PORT)),
        help="port to listen on (GODWORLD_BRAIN_PORT)",
    )
    parser.add_argument(
        "--llama-url",
        default=env.get("GODWORLD_LLAMA_URL", DEFAULT_LLAMA_URL),
        help="where llama.cpp's server is (GODWORLD_LLAMA_URL)",
    )
    parser.add_argument(
        "--queue-limit",
        type=_limit,
        default=env.get("GODWORLD_QUEUE_LIMIT", str(DEFAULT_QUEUE_LIMIT)),
        help="thoughts that can wait before the least important are dropped (GODWORLD_QUEUE_LIMIT)",
    )
    parser.add_argument(
        "--timeout",
        type=_seconds,
        default=env.get("GODWORLD_LLM_TIMEOUT", str(DEFAULT_TIMEOUT_SECONDS)),
        help="seconds an answer may take that somebody waits for, such as to a command (GODWORLD_LLM_TIMEOUT)",
    )
    parser.add_argument(
        "--patient-timeout",
        type=_seconds,
        default=env.get("GODWORLD_LLM_PATIENT_TIMEOUT", str(DEFAULT_PATIENT_SECONDS)),
        help="the same for what nobody waits for, such as plans and news (GODWORLD_LLM_PATIENT_TIMEOUT)",
    )
    parser.add_argument(
        "--memory-db",
        type=Path,
        default=env.get("GODWORLD_MEMORY_DB") or default_memory_db(),
        help="the file with the villagers' memories, made if it isn't there (GODWORLD_MEMORY_DB)",
    )
    parser.add_argument(
        "--thought-log",
        type=Path,
        default=env.get("GODWORLD_THOUGHT_LOG") or default_thought_log(),
        help="where to write down every thought, to play back later (GODWORLD_THOUGHT_LOG)",
    )
    parser.add_argument("--fake-llm", action="store_true", help="make up random answers instead of asking a model")
    return Config(**vars(parser.parse_args(args)))


def _limit(text: str) -> int:
    limit = int(text)
    if limit < 1:
        raise argparse.ArgumentTypeError("at least 1 thought has to fit")
    return limit


def _seconds(text: str) -> float:
    seconds = float(text)
    if not 0 < seconds < float("inf"):
        raise argparse.ArgumentTypeError(f"{text} isn't a time in seconds")
    return seconds


def _port(text: str) -> int:
    port = int(text)
    if not 0 <= port <= 65535:
        raise argparse.ArgumentTypeError(f"{port} isn't a port")
    return port
