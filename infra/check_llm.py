"""Asks the real model one question through the brain's own client.

Not part of `make test` or CI (CLAUDE.md: never call a real model in CI), so it
does nothing without --real.

Usage: uv run python infra/check_llm.py --real [--url http://127.0.0.1:8080]
"""

import argparse
import asyncio
import json
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "brain"))

from godworld_brain.config import DEFAULT_LLAMA_URL  # noqa: E402
from godworld_brain.llm import Failure, LlamaServer  # noqa: E402

QUESTION = (
    "You are Mira, a baker in a small village. You are hungry and it is raining. "
    "Choose one action: eat, bake_bread or sleep. Answer as JSON with the action and "
    "a one-line reason in your own voice."
)
SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": ["action", "reason"],
    "properties": {
        "action": {"enum": ["eat", "bake_bread", "sleep"]},
        "reason": {"type": "string", "minLength": 1, "maxLength": 160},
    },
}


async def ask(url: str) -> int:
    llm = LlamaServer(url)
    start = time.monotonic()
    answer = await llm.complete([{"role": "user", "content": QUESTION}], SCHEMA)
    print(f"{time.monotonic() - start:.1f} s")
    await llm.close()
    if isinstance(answer, Failure):
        print(f"FAILED: {answer.reason}")
        return 1
    print(json.dumps(answer, ensure_ascii=False))
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Ask the real model one question.")
    parser.add_argument("--real", action="store_true", required=True, help="yes, call the real model")
    parser.add_argument("--url", default=DEFAULT_LLAMA_URL, help="llama-server's address (default: %(default)s)")
    return asyncio.run(ask(parser.parse_args().url))


if __name__ == "__main__":
    sys.exit(main())
