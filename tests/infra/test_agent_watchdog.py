"""infra/agent-watchdog.sh with fake pgrep, tmux and claude on PATH."""

import os
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]


def fake(bin_dir: Path, name: str, body: str) -> None:
    path = bin_dir / name
    path.write_text(f"#!/bin/sh\n{body}\n")
    path.chmod(0o755)


@pytest.fixture
def run(tmp_path: Path):
    bin_dir = tmp_path / "bin"
    bin_dir.mkdir()
    log = tmp_path / "tmux.log"
    fake(bin_dir, "tmux", f'echo "$@" >> {log}\n[ "$1" != has-session ] || [ -n "$FAKE_TMUX_HAS" ]')

    home = tmp_path / "home"
    home.mkdir()

    locks = tmp_path / "stop"
    locks.mkdir()

    def go(*args: str, running: bool = False, has_session: bool = False, stopped: bool = False, locked: bool = False):
        fake(bin_dir, "pgrep", "exit 0" if running else "exit 1")
        if stopped:
            (home / ".godworld-agent-stop").touch()
        if locked:
            (locks / "lead").touch()
        env = {
            **os.environ,
            "PATH": f"{bin_dir}:{os.environ['PATH']}",
            "USER": "lead",
            "HOME": str(home),
            "GODWORLD_STOP_DIR": str(locks),
        }
        if has_session:
            env["FAKE_TMUX_HAS"] = "1"
        r = subprocess.run([ROOT / "infra/agent-watchdog.sh", *args], env=env, capture_output=True, text=True)
        calls = log.read_text().splitlines() if log.exists() else []
        return r, [c for c in calls if c.startswith("new-session")]

    return go


def test_nothing_happens_while_a_session_runs(run):
    r, started = run(running=True)
    assert r.returncode == 0, r.stderr
    assert started == []


def test_a_missing_session_is_started_in_tmux(run):
    r, started = run()
    assert r.returncode == 0, r.stderr
    assert len(started) == 1
    assert "-s lead-auto" in started[0]
    assert "--continue --permission-mode auto" in started[0]


def test_a_leftover_tmux_session_is_left_alone(run):
    r, started = run(has_session=True)
    assert r.returncode == 0, r.stderr
    assert started == []


def test_dry_run_starts_nothing(run):
    r, started = run("--dry-run")
    assert "would start" in r.stdout
    assert started == []


def test_the_stop_file_keeps_a_closed_agent_closed(run):
    r, started = run(stopped=True)
    assert r.returncode == 0, r.stderr
    assert started == []


def test_the_shared_lock_keeps_an_agent_shut_off(run):
    r, started = run(locked=True)
    assert r.returncode == 0, r.stderr
    assert "not starting" in r.stdout
    assert started == []
