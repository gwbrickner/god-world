"""Writing thoughts down and playing them back."""

import asyncio
import json
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from godworld_brain.app import create_app
from godworld_brain.config import Config
from godworld_brain.fake_llm import FakeLLM
from godworld_brain.llm import LLM, MAX_TOKENS, Failure, Reply
from godworld_brain.thought_log import ThoughtLog
from godworld_brain.thoughts import build_prompt, think

EXAMPLES = Path(__file__).resolve().parents[1] / "contracts/examples"
REQUEST = json.loads((EXAMPLES / "thought_request.json").read_text())
HELLO = json.loads((EXAMPLES / "hello.json").read_text())
IDLE = {"action": "idle", "target": None, "reason": "Rain again. Ærlig talt."}
WELL = {"action": "go_to", "target": "well", "reason": "I'm thirsty."}


def message(name: str, age: int) -> dict:
    villager = REQUEST["body"]["villager"] | {"age": age}
    return REQUEST | {"body": REQUEST["body"] | {"request_id": name, "villager": villager}}


def run_brain(llm: LLM, log: Path) -> list[dict]:
    """What the sim hears back on three requests."""
    with TestClient(create_app(Config(thought_log=log), llm)) as client:
        with client.websocket_connect("/v1/sim") as sim:
            sim.send_json(HELLO)
            responses = []
            for i, name in enumerate(["tr-a", "tr-b", "tr-c", "tr-d"]):
                sim.send_json(message(name, 20 + i))
                responses.append(sim.receive_json()["body"])
    return responses


def test_a_recorded_run_plays_back_the_same(tmp_path):
    log = tmp_path / "new/thoughts.jsonl"
    # The third isn't on the menu, so it fails the check like a real one would.
    first = run_brain(FakeLLM([WELL, Failure("no answer within 60 s"), {"action": "fly"}, IDLE]), log)
    assert [r["status"] for r in first] == ["ok", "failed", "failed", "ok"]
    again = tmp_path / "again.jsonl"
    assert run_brain(FakeLLM.from_log(log), again) == first
    assert run_brain(FakeLLM.from_log(again), tmp_path / "third.jsonl") == first, "a replay's log plays back too"


COMMAND = json.loads((EXAMPLES / "god_command.json").read_text())


def command(name: str) -> dict:
    return COMMAND | {"tick": 77, "body": COMMAND["body"] | {"command_id": name}}


def run_mixed(llm: LLM, log: Path) -> list[dict]:
    """What the sim hears back on two thoughts and three commands, taking turns."""
    asked = [command("cmd-1"), message("tr-a", 20), command("cmd-2"), message("tr-b", 21), command("cmd-3")]
    responses = []
    with TestClient(create_app(Config(thought_log=log), llm)) as client:
        with client.websocket_connect("/v1/sim") as sim:
            sim.send_json(HELLO)
            for question in asked:
                sim.send_json(question)
                responses.append(sim.receive_json()["body"])
    return responses


def test_commands_and_thoughts_play_back_together(tmp_path):
    entry = next(e for e in COMMAND["body"]["menu"] if e.get("targets"))
    order = {"who": "everyone", "action": entry["id"], "target": entry["targets"][0]["id"], "until": None}
    script = [
        {"cannot": None, "orders": [order]},
        WELL,
        {"cannot": "make it rain", "orders": []},
        IDLE,
        Failure("no answer within 60 s"),
    ]
    log = tmp_path / "log.jsonl"
    first = run_mixed(FakeLLM(script), log)
    assert [len(r["orders"]) for r in first if "orders" in r] == [1, 0, 0]
    assert run_mixed(FakeLLM.from_log(log), tmp_path / "again.jsonl") == first

    entries = [json.loads(line) for line in log.read_text().splitlines()]
    assert [e["kind"] for e in entries] == ["command", "thought", "command", "thought", "command"]
    done = entries[0]
    assert (done["request"], done["tick"], done["answer"]) == (command("cmd-1")["body"], 77, script[0])
    assert json.loads(done["raw"]) == script[0]
    assert "seconds" in done and "timings" in done
    assert [e["read_back"] for e in entries[::2]] == [r["summary"] for r in first if "orders" in r]
    assert entries[4]["failure"] == "no answer within 60 s"


def test_a_log_from_before_commands_still_plays_back(tmp_path):
    log = tmp_path / "log.jsonl"
    first = run_brain(FakeLLM([WELL, IDLE, IDLE, WELL]), log)
    old = [json.loads(line) for line in log.read_text().splitlines()]
    for entry in old:
        del entry["kind"], entry["memories"]
    log.write_text("".join(json.dumps(entry) + "\n" for entry in old))
    assert run_brain(FakeLLM.from_log(log), tmp_path / "again.jsonl") == first


def test_what_is_written_down(tmp_path):
    class Model(LLM):
        async def ask(self, messages, schema, max_tokens=MAX_TOKENS, can_wait=False):
            return Reply(IDLE, '{"action": ...', {"cache_n": 7, "prompt_n": 380}, 12.34567)

    log = ThoughtLog(tmp_path / "log.jsonl")
    asyncio.run(think(REQUEST["body"], Model(), log))
    log.close()
    (line,) = (tmp_path / "log.jsonl").read_text().splitlines()
    entry = json.loads(line)
    assert entry.pop("at").endswith("+00:00")
    assert entry == {
        "kind": "thought",
        "request": REQUEST["body"],
        "memories": {"v-mira": []},
        "reflection": None,
        "messages": [{"role": "user", "content": build_prompt(REQUEST["body"])}],
        "raw": '{"action": ...',
        "answer": IDLE,
        "failure": None,
        "seconds": 12.346,
        "timings": {"cache_n": 7, "prompt_n": 380},
    }


def test_playing_back_something_else_is_an_error(tmp_path):
    path = tmp_path / "log.jsonl"
    log = ThoughtLog(path)
    asyncio.run(think(REQUEST["body"], FakeLLM([IDLE]), log))
    log.close()
    with pytest.raises(AssertionError, match="tr-000045, which had another prompt"):
        asyncio.run(think(message("x", 99)["body"], FakeLLM.from_log(path)))
    replay = FakeLLM.from_log(path)
    asyncio.run(think(REQUEST["body"], replay))
    with pytest.raises(AssertionError, match="no more thoughts"):
        asyncio.run(think(REQUEST["body"], replay))


def test_old_files_make_room(tmp_path):
    log = ThoughtLog(tmp_path / "log.jsonl", max_bytes=10_000, max_files=3)
    for i in range(30):
        asyncio.run(think(message(f"tr-{i}", 20)["body"], FakeLLM([IDLE]), log))
    log.close()
    files = sorted(tmp_path.iterdir())
    assert [f.name for f in files] == ["log.jsonl", "log.jsonl.1", "log.jsonl.2"]
    assert all(0 < f.stat().st_size <= 10_000 for f in files)
    names = [json.loads(line)["request"]["request_id"] for f in reversed(files) for line in f.read_text().splitlines()]
    assert names == [f"tr-{i}" for i in range(30 - len(names), 30)], "the newest, whole and in order"


def test_a_log_that_cannot_be_written_does_not_stop_the_thought(tmp_path, monkeypatch, capsys):
    log = ThoughtLog(tmp_path / "log.jsonl")

    def fail(*_):
        raise OSError("disk full")

    monkeypatch.setattr(log._file, "flush", fail)
    assert asyncio.run(think(REQUEST["body"], FakeLLM([IDLE]), log))["status"] == "ok"
    assert "disk full" in capsys.readouterr().err
