"""Settings from the command line, or else the environment, or else the defaults."""

import argparse
from collections.abc import Mapping, Sequence
from dataclasses import dataclass

DEFAULT_HOST = "127.0.0.1"
DEFAULT_PORT = 8765
DEFAULT_LLAMA_URL = "http://127.0.0.1:8080"
DEFAULT_QUEUE_LIMIT = 20  # placeholder


@dataclass(frozen=True)
class Config:
    host: str = DEFAULT_HOST
    port: int = DEFAULT_PORT
    llama_url: str = DEFAULT_LLAMA_URL
    queue_limit: int = DEFAULT_QUEUE_LIMIT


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
    return Config(**vars(parser.parse_args(args)))


def _limit(text: str) -> int:
    limit = int(text)
    if limit < 1:
        raise argparse.ArgumentTypeError("at least 1 thought has to fit")
    return limit


def _port(text: str) -> int:
    port = int(text)
    if not 0 <= port <= 65535:
        raise argparse.ArgumentTypeError(f"{port} isn't a port")
    return port
