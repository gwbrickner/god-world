"""The model client against a made-up llama-server, and the fake model."""

import asyncio
import json
import re
import socket

import httpx2
import pytest
from godworld_brain.fake_llm import FakeLLM
from godworld_brain.llm import MAX_TOKENS, Failure, LlamaServer

MESSAGES = [{"role": "user", "content": "What now?"}]
SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": ["action"],
    "properties": {"action": {"enum": ["eat", "sleep"]}},
}
EAT = {"action": "eat"}


def reply(text: str | None, finish_reason: str = "stop") -> httpx2.Response:
    return httpx2.Response(200, json={"choices": [{"message": {"content": text}, "finish_reason": finish_reason}]})


def complete(handler, *, timeout: float = 5.0, schema: dict = SCHEMA) -> dict | Failure:
    async def run():
        llm = LlamaServer("http://model:8080", timeout, httpx2.MockTransport(handler))
        try:
            return await llm.complete(MESSAGES, schema)
        finally:
            await llm.close()

    return asyncio.run(run())


def test_asks_for_the_schema_and_returns_the_object():
    asked = []

    def handler(request):
        asked.append(request)
        return reply(json.dumps(EAT))

    assert complete(handler) == EAT
    assert str(asked[0].url) == "http://model:8080/v1/chat/completions"
    body = json.loads(asked[0].content)
    assert body["messages"] == MESSAGES
    assert body["response_format"] == {"type": "json_schema", "json_schema": {"name": "answer", "schema": SCHEMA}}
    assert body["chat_template_kwargs"] == {"enable_thinking": False}
    assert body["max_tokens"] == MAX_TOKENS


@pytest.mark.parametrize(
    ("more", "heard"),
    [
        ({"timings": {"cache_n": 625, "prompt_n": 64, "prompt_ms": 1300.5}}, [(625, 64)]),
        ({"timings": {"prompt_n": 64}}, []),
        ({"timings": None}, []),
        ({}, []),
    ],
)
def test_reports_how_much_of_the_prompt_was_reused(more, heard):
    got = []

    async def run():
        body = {"choices": [{"message": {"content": json.dumps(EAT)}, "finish_reason": "stop"}]} | more
        transport = httpx2.MockTransport(lambda request: httpx2.Response(200, json=body))
        llm = LlamaServer("http://model:8080", 5.0, transport, lambda reused, read: got.append((reused, read)))
        try:
            return await llm.complete(MESSAGES, SCHEMA)
        finally:
            await llm.close()

    assert asyncio.run(run()) == EAT
    assert got == heard


@pytest.mark.parametrize(
    ("response", "reason"),
    [
        (reply("{"), "isn't valid JSON"),
        (reply(""), "isn't valid JSON"),
        (reply(None), "isn't valid JSON"),
        (reply("NaN"), "isn't valid JSON"),
        (reply("[1]"), "isn't an object"),
        (reply('{"action": "fly"}'), r"schema at \$\.action"),
        (reply("{}"), "'action' is a required property"),
        (reply('{"action": "ea', "length"), "cut off"),
        (httpx2.Response(200, text="hello"), "no answer in it"),
        (httpx2.Response(200, json={"choices": []}), "no answer in it"),
        (httpx2.Response(200, json=[]), "no answer in it"),
        (httpx2.Response(503, text="Loading model"), "said 503: Loading model"),
    ],
)
def test_unusable_replies_are_failures(response, reason):
    answer = complete(lambda request: response)
    assert isinstance(answer, Failure)
    assert re.search(reason, answer.reason)


def test_the_raw_text_and_timings_come_along():
    async def ask(text, finish_reason="stop"):
        body = {"choices": [{"message": {"content": text}, "finish_reason": finish_reason}], "timings": {"cache_n": 1}}
        transport = httpx2.MockTransport(lambda request: httpx2.Response(200, json=body))
        llm = LlamaServer("http://model:8080", 5.0, transport)
        try:
            return await llm.ask(MESSAGES, SCHEMA)
        finally:
            await llm.close()

    good = asyncio.run(ask('{ "action":"eat" }'))
    assert (good.answer, good.raw, good.timings) == (EAT, '{ "action":"eat" }', {"cache_n": 1})
    assert good.seconds > 0
    bad = asyncio.run(ask('{"action": "ea', "length"))
    assert isinstance(bad.answer, Failure)
    assert bad.raw == '{"action": "ea'


def test_a_slow_model_is_given_up_on():
    async def handler(request):
        await asyncio.sleep(30)

    assert complete(handler, timeout=0.05) == Failure("no answer within 0.05 s")


def test_what_nobody_waits_for_gets_more_time():
    async def handler(request):
        await asyncio.sleep(0.1)
        return reply('{"action": "eat"}')

    async def ask(can_wait):
        llm = LlamaServer("http://model:8080", 0.02, httpx2.MockTransport(handler), patient_seconds=5.0)
        try:
            return (await llm.ask(MESSAGES, SCHEMA, can_wait=can_wait)).answer
        finally:
            await llm.close()

    assert asyncio.run(ask(can_wait=True)) == EAT
    assert asyncio.run(ask(can_wait=False)) == Failure("no answer within 0.02 s")


@pytest.mark.parametrize(
    "error", [httpx2.ConnectError("refused"), httpx2.ReadError(""), httpx2.RemoteProtocolError("x")]
)
def test_a_broken_connection_is_a_failure(error):
    def handler(request):
        raise error

    answer = complete(handler)
    assert isinstance(answer, Failure)
    assert answer.reason.startswith("can't reach the model server: ")


def test_a_real_refused_connection_is_a_failure(unused_port):
    async def run():
        llm = LlamaServer(f"http://127.0.0.1:{unused_port}")
        try:
            return await llm.complete(MESSAGES, SCHEMA)
        finally:
            await llm.close()

    answer = asyncio.run(run())
    assert isinstance(answer, Failure)
    assert "can't reach" in answer.reason


@pytest.fixture
def unused_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def test_a_wrong_schema_is_a_failure():
    answer = complete(lambda request: reply("{}"), schema={"type": "no such type"})
    assert isinstance(answer, Failure)
    assert "the schema itself is wrong" in answer.reason


def test_one_request_at_a_time_in_order_even_after_a_failure():
    running = 0
    most = 0
    order = []

    async def handler(request):
        nonlocal running, most
        running += 1
        most = max(most, running)
        order.append(json.loads(request.content)["messages"][0]["content"])
        await asyncio.sleep(0.01)
        running -= 1
        return httpx2.Response(500) if len(order) == 1 else reply(json.dumps(EAT))

    async def run():
        llm = LlamaServer("http://model", 5.0, httpx2.MockTransport(handler))
        asks = [llm.complete([{"role": "user", "content": str(i)}], SCHEMA) for i in range(5)]
        answers = await asyncio.gather(*asks)
        await llm.close()
        return answers

    answers = asyncio.run(run())
    assert most == 1
    assert order == ["0", "1", "2", "3", "4"]
    assert isinstance(answers[0], Failure)
    assert answers[1:] == [EAT] * 4


def test_waiting_for_a_turn_does_not_use_up_the_timeout():
    async def handler(request):
        await asyncio.sleep(0.1)
        return reply(json.dumps(EAT))

    async def run():
        llm = LlamaServer("http://model", 0.25, httpx2.MockTransport(handler))
        answers = await asyncio.gather(*[llm.complete(MESSAGES, SCHEMA) for _ in range(4)])
        await llm.close()
        return answers

    assert asyncio.run(run()) == [EAT] * 4


def ask(fake: FakeLLM) -> dict | Failure:
    return asyncio.run(fake.complete(MESSAGES, SCHEMA))


def test_the_fake_answers_from_a_list_and_records_questions():
    fake = FakeLLM([EAT, Failure("busy"), {"action": "fly"}])
    assert ask(fake) == EAT
    assert ask(fake) == Failure("busy")
    assert isinstance(ask(fake), Failure), "checked like a real answer"
    assert [(a.messages, a.schema) for a in fake.asked] == [(MESSAGES, SCHEMA)] * 3
    with pytest.raises(AssertionError, match="no answer number 4"):
        ask(fake)


def test_the_fake_answers_from_a_function():
    fake = FakeLLM(lambda messages, schema: {"action": schema["properties"]["action"]["enum"][1]})
    assert ask(fake) == {"action": "sleep"}
