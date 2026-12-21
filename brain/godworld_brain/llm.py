"""The one place the brain calls the model through."""

import asyncio
import json
import logging
from collections.abc import Callable
from dataclasses import dataclass
from typing import Protocol

import httpx2
from jsonschema import Draft202012Validator, SchemaError

log = logging.getLogger(__name__)

DEFAULT_TIMEOUT_SECONDS = 60.0

# Placeholders until real prompts exist. The benchmark's thoughts took about 47 tokens.
MAX_TOKENS = 256
TEMPERATURE = 0.7


@dataclass(frozen=True)
class Failure:
    """The model gave no usable answer."""

    reason: str


class LLM(Protocol):
    async def complete(self, messages: list[dict], schema: dict) -> dict | Failure:
        """Answers chat messages with an object that matches the schema.

        The model never sees the schema, which only limits what it can write, so
        the messages have to describe the answer too.
        """


class LlamaServer:
    """llama.cpp's llama-server. One request at a time, since it runs on the CPU."""

    def __init__(
        self,
        url: str,
        timeout_seconds: float = DEFAULT_TIMEOUT_SECONDS,
        transport: httpx2.AsyncBaseTransport | None = None,
        on_prompt: Callable[[int, int], None] | None = None,
    ) -> None:
        """`on_prompt` hears how many prompt tokens each call reused from the one before, and read."""
        self._timeout_seconds = timeout_seconds
        # No timeout of its own: that one is per read, and ours covers the whole call.
        self._client = httpx2.AsyncClient(base_url=url, timeout=None, transport=transport)
        self._turn = asyncio.Lock()
        self._on_prompt = on_prompt

    async def close(self) -> None:
        await self._client.aclose()

    async def complete(self, messages: list[dict], schema: dict) -> dict | Failure:
        async with self._turn:
            answer = await self._ask(messages, schema)
        if isinstance(answer, Failure):
            log.warning("no answer from the model: %s", answer.reason)
        return answer

    async def _ask(self, messages: list[dict], schema: dict) -> dict | Failure:
        body = {
            "messages": messages,
            "temperature": TEMPERATURE,
            "max_tokens": MAX_TOKENS,
            "response_format": {"type": "json_schema", "json_schema": {"name": "answer", "schema": schema}},
            "chat_template_kwargs": {"enable_thinking": False},
        }
        try:
            async with asyncio.timeout(self._timeout_seconds):
                response = await self._client.post("/v1/chat/completions", json=body)
        except TimeoutError:
            return Failure(f"no answer within {self._timeout_seconds:g} s")
        except httpx2.HTTPError as e:
            return Failure(f"can't reach the model server: {e or type(e).__name__}")
        if response.status_code != 200:
            return Failure(f"the model server said {response.status_code}: {response.text[:200]}")
        try:
            reply = response.json()
            choice = reply["choices"][0]
            text = choice["message"]["content"]
            was_cut_off = choice["finish_reason"] == "length"
        except (ValueError, LookupError, TypeError):
            return Failure("the model server's reply has no answer in it")
        self._report_prompt(reply.get("timings"))
        if was_cut_off:
            return Failure(f"the answer was cut off at {MAX_TOKENS} tokens")
        return check_answer(text, schema)

    def _report_prompt(self, timings: object) -> None:
        """llama.cpp adds `timings` to its replies. Other servers may not."""
        if self._on_prompt is None or not isinstance(timings, dict):
            return
        reused, read = timings.get("cache_n"), timings.get("prompt_n")
        if isinstance(reused, int) and isinstance(read, int):
            self._on_prompt(reused, read)


def check_answer(text: str | None, schema: dict) -> dict | Failure:
    """The object in the model's text, if it is one and matches the schema."""
    try:
        answer = json.loads(text, parse_constant=_reject_constant)
    except (ValueError, TypeError, RecursionError):
        return Failure("the answer isn't valid JSON")
    if not isinstance(answer, dict):
        return Failure("the answer isn't an object")
    try:
        Draft202012Validator.check_schema(schema)
    except SchemaError as e:
        return Failure(f"bug: the schema itself is wrong: {e.message}")
    error = next(Draft202012Validator(schema).iter_errors(answer), None)
    if error is not None:
        return Failure(f"the answer doesn't match the schema at {error.json_path}: {error.message[:200]}")
    return answer


def _reject_constant(name: str) -> None:
    raise ValueError(f"{name} isn't JSON")
