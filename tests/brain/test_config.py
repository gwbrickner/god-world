from pathlib import Path

import pytest
from godworld_brain.config import Config, load


def test_defaults():
    assert load([], {}) == Config(host="127.0.0.1", port=8765, llama_url="http://127.0.0.1:8080")


def test_options_beat_the_environment():
    env = {"GODWORLD_BRAIN_HOST": "0.0.0.0", "GODWORLD_BRAIN_PORT": "9000", "GODWORLD_LLAMA_URL": "http://a:1"}
    assert load([], env) == Config("0.0.0.0", 9000, "http://a:1")
    args = ["--host", "::1", "--port", "9001", "--llama-url", "http://b:2"]
    assert load(args, env) == Config("::1", 9001, "http://b:2")


def test_where_memories_are_kept(tmp_path):
    assert load([], {}).memory_db == tmp_path / "data/godworld/memory.sqlite"
    env = {"GODWORLD_MEMORY_DB": "/a.sqlite"}
    assert load([], env).memory_db == Path("/a.sqlite")
    assert load(["--memory-db", "/b.sqlite"], env).memory_db == Path("/b.sqlite")


def test_where_thoughts_are_logged(tmp_path):
    assert load([], {}).thought_log == tmp_path / "data/godworld/thoughts.jsonl"
    env = {"GODWORLD_THOUGHT_LOG": "/a.jsonl"}
    assert load([], env).thought_log == Path("/a.jsonl")
    assert load(["--thought-log", "/b.jsonl"], env).thought_log == Path("/b.jsonl")


def test_memories_are_kept_out_of_the_repo_by_default(monkeypatch):
    monkeypatch.delenv("XDG_DATA_HOME")
    path = load([], {}).memory_db
    assert path == Path.home() / ".local/share/godworld/memory.sqlite"


@pytest.mark.parametrize("port", ["70000", "-1", "x", ""])
def test_a_bad_port_is_refused(port):
    with pytest.raises(SystemExit):
        load([f"--port={port}"], {})
    with pytest.raises(SystemExit):
        load([], {"GODWORLD_BRAIN_PORT": port})


def test_time_limits_are_settings():
    assert (load([], {}).timeout, load([], {}).patient_timeout) == (60.0, 120.0)
    env = {"GODWORLD_LLM_TIMEOUT": "30", "GODWORLD_LLM_PATIENT_TIMEOUT": "200"}
    config = load(["--timeout", "45"], env)
    assert (config.timeout, config.patient_timeout) == (45.0, 200.0)
    with pytest.raises(SystemExit):
        load(["--timeout", "0"], {})
