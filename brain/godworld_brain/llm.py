"""The one place the brain calls the model through."""

import asyncio
import json
import logging
import time
from abc import ABC, abstractmethod
from collections.abc import Callable
from dataclasses import dataclass, field, replace

import httpx2
from jsonschema import Draft202012Validator, SchemaError

log = logging.getLogger(__name__)

# For what somebody waits for, and for the rest: on a busy day, reading a long prompt alone takes 40 seconds (#471).
DEFAULT_TIMEOUT_SECONDS = 60.0
DEFAULT_PATIENT_SECONDS = 120.0

# Placeholders until real prompts exist. The benchmark's thoughts took about 47 tokens.
MAX_TOKENS = 320
TEMPERATURE = 0.7


@dataclass(frozen=True)
class Failure:
    """The model gave no usable answer."""

    reason: str


@dataclass(frozen=True)
class Reply:
    answer: dict | Failure
    raw: str | None = None  # what the model wrote, if it got that far
    timings: dict = field(default_factory=dict)  # llama.cpp's own
    seconds: float = 0.0


class LLM(ABC):
    async def complete(self, messages: list[dict], schema: dict) -> dict | Failure:
        """Just the answer of ask()."""
        return (await self.ask(messages, schema)).answer

    @abstractmethod
    async def ask(
        self, messages: list[dict], schema: dict, max_tokens: int = MAX_TOKENS, can_wait: bool = False
    ) -> Reply:
        """Answers chat messages with an object that matches the schema, of at most `max_tokens`. It gets more time when
        it `can_wait`, because nobody is waiting for it.

        The model never sees the schema, which only limits what it can write, so
        the messages have to describe the answer too.
        """


class LlamaServer(LLM):
    """llama.cpp's llama-server. One request at a time, since it runs on the CPU."""

    def __init__(
        self,
        url: str,
        timeout_seconds: float = DEFAULT_TIMEOUT_SECONDS,
        transport: httpx2.AsyncBaseTransport | None = None,
        on_prompt: Callable[[int, int], None] | None = None,
        patient_seconds: float = DEFAULT_PATIENT_SECONDS,
    ) -> None:
        """`on_prompt` hears how many prompt tokens each call reused from the one before, and read."""
        self._timeout_seconds = timeout_seconds
        self._patient_seconds = max(patient_seconds, timeout_seconds)
        # No timeout of its own: that one is per read, and ours covers the whole call.
        self._client = httpx2.AsyncClient(base_url=url, timeout=None, transport=transport)
        self._turn = asyncio.Lock()
        self._on_prompt = on_prompt

    async def close(self) -> None:
        await self._client.aclose()

    async def ask(
        self, messages: list[dict], schema: dict, max_tokens: int = MAX_TOKENS, can_wait: bool = False
    ) -> Reply:
        async with self._turn:
            started = time.monotonic()
            seconds = self._patient_seconds if can_wait else self._timeout_seconds
            reply = await self._ask(messages, schema, max_tokens, seconds)
            reply = replace(reply, seconds=time.monotonic() - started)
        if isinstance(reply.answer, Failure):
            log.warning("no answer from the model: %s", reply.answer.reason)
        return reply

    async def _ask(self, messages: list[dict], schema: dict, max_tokens: int, seconds: float) -> Reply:
        body = {
            "messages": messages,
            "temperature": TEMPERATURE,
            "max_tokens": max_tokens,
            "response_format": {"type": "json_schema", "json_schema": {"name": "answer", "schema": schema}},
            "chat_template_kwargs": {"enable_thinking": False},
        }
        try:
            async with asyncio.timeout(seconds):
                response = await self._client.post("/v1/chat/completions", json=body)
        except TimeoutError:
            return Reply(Failure(f"no answer within {seconds:g} s"))
        except httpx2.HTTPError as e:
            return Reply(Failure(f"can't reach the model server: {e or type(e).__name__}"))
        if response.status_code != 200:
            return Reply(Failure(f"the model server said {response.status_code}: {response.text[:200]}"))
        try:
            reply = response.json()
            choice = reply["choices"][0]
            text = choice["message"]["content"]
            was_cut_off = choice["finish_reason"] == "length"
        except (ValueError, LookupError, TypeError):
            return Reply(Failure("the model server's reply has no answer in it"), response.text)
        # llama.cpp adds these. Other servers may not.
        timings = reply["timings"] if isinstance(reply.get("timings"), dict) else {}
        self._report_prompt(timings)
        if was_cut_off:
            return Reply(Failure(f"the answer was cut off at {max_tokens} tokens"), text, timings)
        return Reply(check_answer(text, schema), text, timings)

    def _report_prompt(self, timings: dict) -> None:
        reused, read = timings.get("cache_n"), timings.get("prompt_n")
        if self._on_prompt is not None and isinstance(reused, int) and isinstance(read, int):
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
