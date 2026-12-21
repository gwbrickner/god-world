"""The brain's side of the sim-brain contract, over a WebSocket."""

import json
import logging
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from godworld_brain import messages
from godworld_brain.app import create_app
from godworld_brain.config import Config
from godworld_brain.fake_llm import FakeLLM
from godworld_brain.llm import Failure
from starlette.websockets import WebSocketDisconnect

CONTRACTS = Path(__file__).resolve().parents[1] / "contracts"
EXAMPLES = {p.stem: json.loads(p.read_text()) for p in sorted((CONTRACTS / "examples").glob("*.json"))}
INVALID = {p.stem: json.loads(p.read_text()) for p in sorted((CONTRACTS / "invalid").glob("*.json"))}
FROM_SIM = sorted(n for n, m in EXAMPLES.items() if m["type"] in messages.FROM_SIM and m["type"] != "hello")
FROM_BRAIN = sorted(n for n, m in EXAMPLES.items() if m["type"] in messages.FROM_BRAIN)
HELLO = EXAMPLES["hello"]


@pytest.fixture
def client():
    with TestClient(create_app(Config(), FakeLLM(lambda messages, schema: Failure("no model here")))) as c:
        yield c


def is_connected(client) -> bool:
    health = client.get("/v1/health").json()
    assert health["ok"] is True
    return health["sim_connected"]


def send(client, message_type: str, body: dict) -> bool:
    return client.portal.call(client.app.state.sim_link.send, message_type, body)


def assert_still_talking(client, sim) -> None:
    """The brain handles messages in order, so its reply shows it took all the earlier ones."""
    sim.send_text("not JSON")
    assert closed(sim) == (1008, "not valid JSON")


def closed(sim) -> tuple[int, str]:
    with pytest.raises(WebSocketDisconnect) as e:
        while True:  # past any answers sent before it closed
            sim.receive_text()
    return e.value.code, e.value.reason


def test_every_type_goes_one_way():
    types = json.loads((messages.SCHEMAS / "envelope.schema.json").read_text())["properties"]["type"]["enum"]
    assert messages.FROM_SIM | messages.FROM_BRAIN == set(types)
    assert not messages.FROM_SIM & messages.FROM_BRAIN


def test_handshake_and_health(client):
    assert not is_connected(client)
    with client.websocket_connect("/v1/sim") as sim:
        assert not is_connected(client), "not before hello"
        sim.send_json(HELLO)
        wait_until_connected(client)
        assert_still_talking(client, sim)
    assert not is_connected(client)


@pytest.mark.parametrize("name", FROM_SIM)
def test_accepts_every_example_from_the_sim(client, name):
    with client.websocket_connect("/v1/sim") as sim:
        sim.send_json(HELLO)
        sim.send_json(EXAMPLES[name])
        assert_still_talking(client, sim)


@pytest.mark.parametrize("name", FROM_SIM)
def test_nothing_comes_before_hello(client, name):
    with client.websocket_connect("/v1/sim") as sim:
        sim.send_json(EXAMPLES[name])
        assert closed(sim) == (1008, f"expected hello first, got {EXAMPLES[name]['type']}")


def test_wrong_version(client):
    with client.websocket_connect("/v1/sim") as sim:
        sim.send_json(HELLO | {"v": 2})
        assert closed(sim) == (1008, "this brain speaks contract version 1")


@pytest.mark.parametrize("name", INVALID)
def test_invalid_messages_close_the_connection(client, name):
    with client.websocket_connect("/v1/sim") as sim:
        sim.send_json(HELLO)
        sim.send_json(INVALID[name])
        code, reason = closed(sim)
        assert code == 1008
        assert 0 < len(reason.encode()) <= 123


@pytest.mark.parametrize("text", ["", "hi", "[]", "null", '{"v": NaN}', "[" * 100_000, '{"v": 1}'])
def test_text_that_is_no_message(client, text):
    with client.websocket_connect("/v1/sim") as sim:
        sim.send_text(text)
        assert closed(sim)[0] == 1008


def test_the_reason_says_what_is_wrong_even_in_long_messages(client):
    with client.websocket_connect("/v1/sim") as sim:
        sim.send_json(HELLO | {"body": {"world_id": "é" * 500, "sim_version": "1"}})
        assert closed(sim)[1].startswith("hello.world_id: ")


def test_binary_frames_are_refused(client):
    with client.websocket_connect("/v1/sim") as sim:
        sim.send_bytes(json.dumps(HELLO).encode())
        assert closed(sim) == (1008, "expected a text frame")


def test_wrong_way_and_repeated_hello(client):
    with client.websocket_connect("/v1/sim") as sim:
        sim.send_json(HELLO)
        sim.send_json(EXAMPLES["action_response"])
        assert closed(sim) == (1008, "action_response goes the other way")
    with client.websocket_connect("/v1/sim") as sim:
        sim.send_json(HELLO)
        sim.send_json(HELLO)
        assert closed(sim) == (1008, "already said hello")


def test_a_second_sim_is_refused_and_the_first_stays(client):
    with client.websocket_connect("/v1/sim") as first:
        with client.websocket_connect("/v1/sim") as second:
            assert closed(second) == (1008, "another sim is already connected")
        first.send_json(HELLO)
        first.send_json(EXAMPLES["thought_request"])
        assert_still_talking(client, first)
    with client.websocket_connect("/v1/sim") as third:
        third.send_json(HELLO)
        assert_still_talking(client, third)


def wait_until_connected(client) -> None:
    for _ in range(1000):
        if is_connected(client):
            return
    pytest.fail("the brain never took the hello")


@pytest.mark.parametrize("name", FROM_BRAIN)
def test_sends_valid_messages_with_the_sims_tick(client, name):
    example = EXAMPLES[name]
    assert not send(client, example["type"], example["body"]), "nobody is connected"
    with client.websocket_connect("/v1/sim") as sim:
        sim.send_json(HELLO | {"tick": 77})
        wait_until_connected(client)
        assert send(client, example["type"], example["body"])
        sent = sim.receive_json()
        messages.check(sent, messages.FROM_BRAIN)
        assert (sent["type"], sent["tick"], sent["body"]) == (example["type"], 77, example["body"])
        assert sent["id"].startswith("brain-")


def test_never_sends_a_message_that_breaks_the_contract(client, caplog):
    good = EXAMPLES["action_response"]["body"]
    with client.websocket_connect("/v1/sim") as sim:
        sim.send_json(HELLO)
        wait_until_connected(client)
        with caplog.at_level(logging.ERROR):
            assert not send(client, "action_response", {"status": "ok"})
            assert not send(client, "hello", HELLO["body"])
        assert [r.levelname for r in caplog.records] == ["ERROR", "ERROR"]
        assert send(client, "action_response", good)
        assert sim.receive_json()["body"] == good, "only the good one arrived"
