"""infra/agent-watchdog.sh with fake pgrep, tmux and claude on PATH."""

import json
import os
import subprocess
import time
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

    def go(
        *args: str,
        running: bool = False,
        has_session: bool = False,
        stopped: bool = False,
        locked: bool = False,
        usage: dict | None = None,
    ):
        fake(bin_dir, "pgrep", "exit 0" if running else "exit 1")
        if usage is not None:
            (home / ".godworld-usage.json").write_text(json.dumps({"rate_limits": {"seven_day": usage}}))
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


def test_no_start_at_95_percent_of_the_week(run):
    r, started = run(usage={"used_percentage": 96, "resets_at": time.time() + 3600})
    assert r.returncode == 0, r.stderr
    assert "at or over the limit" in r.stdout
    assert started == []


def test_starts_again_once_the_week_has_reset(run):
    r, started = run(usage={"used_percentage": 85, "resets_at": time.time() - 60})
    assert r.returncode == 0, r.stderr
    assert len(started) == 1


def test_starts_under_the_limit(run):
    r, started = run(usage={"used_percentage": 42, "resets_at": time.time() + 3600})
    assert r.returncode == 0, r.stderr
    assert len(started) == 1


def test_works_without_user_set_as_under_cron(run, monkeypatch):
    monkeypatch.delenv("USER", raising=False)
    r = subprocess.run(
        [ROOT / "infra/agent-watchdog.sh", "--dry-run"],
        env={k: v for k, v in os.environ.items() if k != "USER"} | {"GODWORLD_STOP_DIR": "/nonexistent"},
        capture_output=True,
        text=True,
    )
    assert "unbound variable" not in r.stderr
    assert r.returncode == 0, r.stderr
