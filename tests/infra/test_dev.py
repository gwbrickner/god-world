"""infra/dev.py: free ports, and stopping exactly what it started."""

import importlib.util
import json
import os
import socket
import subprocess
import sys
from dataclasses import asdict, replace
from pathlib import Path

import pytest

SCRIPT = Path(__file__).resolve().parents[2] / "infra/dev.py"
spec = importlib.util.spec_from_file_location("dev", SCRIPT)
dev = importlib.util.module_from_spec(spec)
sys.modules["dev"] = dev
spec.loader.exec_module(dev)

SLEEP = ["sleep", "60"]


@pytest.fixture
def folder(tmp_path):
    yield tmp_path
    for name in dev.FIRST_PORTS:
        dev.stop_program(tmp_path, name)


def test_a_taken_port_is_skipped():
    with socket.socket() as taken:
        taken.bind(("", 0))
        taken.listen()
        port = taken.getsockname()[1]
        assert port < dev.free_port(port) < port + dev.PORTS_TO_TRY


def test_no_free_port_is_said(monkeypatch):
    monkeypatch.setattr(dev, "PORTS_TO_TRY", 1)
    with socket.socket() as taken:
        taken.bind(("", 0))
        taken.listen()
        with pytest.raises(dev.Problem, match="no free port"):
            dev.free_port(taken.getsockname()[1])


def test_two_starts_take_turns(monkeypatch):
    monkeypatch.setattr(dev, "LOCK", f"\0godworld-dev-test-{os.getpid()}")
    with dev.one_start_at_a_time():
        with pytest.raises(dev.Problem, match="someone else"), dev.one_start_at_a_time(seconds=0.3):
            pass
    with dev.one_start_at_a_time(seconds=0):
        pass


def test_a_program_is_found_again_and_stopped(folder):
    program = dev.launch(folder, "world", 9000, SLEEP)
    assert dev.running(folder, "world") == program
    assert dev.stop_program(folder, "world")
    assert dev.start_time(program.pid) is None
    assert not dev.pid_file(folder, "world").exists()
    assert not dev.stop_program(folder, "world")


def test_another_program_with_the_same_id_is_left_alone(folder):
    other = subprocess.Popen(SLEEP)
    try:
        mine = dev.Program(other.pid, dev.start_time(other.pid), 9000)
        earlier = replace(mine, started=str(int(mine.started) - 1))
        dev.pid_file(folder, "world").write_text(json.dumps(asdict(earlier)))
        assert dev.running(folder, "world") is None
        assert not dev.stop_program(folder, "world")
        assert other.poll() is None
    finally:
        other.kill()
        other.wait()


def test_a_broken_pid_file_counts_as_not_running(folder):
    for text in ("", "[]", '{"pid": 1}'):
        dev.pid_file(folder, "world").write_text(text)
        assert dev.running(folder, "world") is None


def test_a_program_that_wont_stop_is_said_and_kept(folder):
    script = "trap '' TERM; echo ready; while true; do sleep 0.1; done"
    program = dev.launch(folder, "world", 9000, ["bash", "-c", script])
    try:
        while "ready" not in (folder / "world.log").read_text():
            pass
        with pytest.raises(dev.Problem, match="still stopping"):
            dev.stop_program(folder, "world", seconds=0.3)
        assert dev.running(folder, "world") == program
    finally:
        subprocess.run(["kill", "-9", str(program.pid)], check=True)


def test_a_program_that_fails_to_start_shows_its_log(folder):
    program = dev.launch(folder, "brain", 9100, ["bash", "-c", "echo no luck; exit 1"])
    with pytest.raises(dev.Problem, match="no luck"):
        dev.wait_until_listening(folder, "brain", program)


def test_part_of_it_running_is_refused(folder):
    dev.launch(folder, "world", 9000, SLEEP)
    with pytest.raises(dev.Problem, match="make stop"):
        dev.start(folder, is_real=False)


def test_the_brain_only_gets_the_real_model_when_asked(tmp_path):
    ports = {"brain": 1, "world": 2, "panel": 3}
    assert "--fake-llm" in dev.commands(tmp_path, ports, is_real=False)["brain"][0]
    assert "--fake-llm" not in dev.commands(tmp_path, ports, is_real=True)["brain"][0]


def test_each_user_has_their_own_folder(monkeypatch):
    monkeypatch.delenv("XDG_DATA_HOME", raising=False)
    monkeypatch.setenv("HOME", "/home/someone")
    assert dev.data_dir() == Path("/home/someone/.local/share/godworld/dev")
