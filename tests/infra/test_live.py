"""infra/live.py, with real git repos and databases, a fake systemctl and a fake ping."""

import os
import re
import shutil
import sqlite3
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
UNITS = ("godworld-live-brain.service", "godworld-live-world.service", "godworld-live-panel.service")
GIT_ENV = {
    "GIT_CONFIG_GLOBAL": "/dev/null",
    "GIT_AUTHOR_NAME": "t",
    "GIT_AUTHOR_EMAIL": "t@example.com",
    "GIT_COMMITTER_NAME": "t",
    "GIT_COMMITTER_EMAIL": "t@example.com",
}
# Fails for the versions listed in the file `bad`. Such a version has also written to the world.
PING = """#!/usr/bin/env python3
import os, pathlib, sqlite3, sys
bad = pathlib.Path(os.environ["BAD"])
if bad.exists() and pathlib.Path.cwd().name in bad.read_text():
    db = sqlite3.connect(os.environ["GODWORLD_LIVE_DIR"] + "/saves/world.sqlite")
    db.execute("UPDATE world SET day = 999")
    db.commit()
    sys.exit("time stands still at tick 5")
"""


class Live:
    def __init__(self, tmp: Path):
        self.dir = tmp / "live"
        self.origin = tmp / "origin"
        self.calls = tmp / "calls.log"
        self.pushes = tmp / "pushes.log"
        self.bad = tmp / "bad"
        fake_bin = tmp / "bin"
        for folder in (tmp / "home", fake_bin, self.origin / "infra/systemd"):
            folder.mkdir(parents=True)
        self.script(fake_bin / "systemctl", f'#!/bin/sh\necho "$@" >> {self.calls}\n')
        self.script(tmp / "ping", PING)
        self.script(self.origin / "infra/notify.sh", f'#!/bin/sh\necho "$1 $2" >> {self.pushes}\n')
        for unit in UNITS:
            shutil.copy(ROOT / "infra/systemd" / unit, self.origin / "infra/systemd")
        self.env = {
            **GIT_ENV,
            "PATH": f"{fake_bin}:/usr/bin:/bin",
            "HOME": str(tmp / "home"),
            "GODWORLD_LIVE_DIR": str(self.dir),
            "GODWORLD_LIVE_ORIGIN": str(self.origin),
            "GODWORLD_LIVE_PING": str(tmp / "ping"),
            "GODWORLD_UV": "/bin/true",
            "BAD": str(self.bad),
        }
        self.git("init", "-q", "-b", "main")
        self.first = self.commit("first")

    def script(self, path: Path, text: str) -> None:
        path.write_text(text)
        path.chmod(0o755)

    def git(self, *args: str) -> str:
        done = subprocess.run(["git", *args], cwd=self.origin, env=self.env, capture_output=True, text=True, check=True)
        return done.stdout.strip()

    def commit(self, name: str) -> str:
        (self.origin / name).write_text(name)
        self.git("add", "-A")
        self.git("commit", "-qm", name)
        return self.git("rev-parse", "HEAD")

    def run(self, *args: str) -> subprocess.CompletedProcess:
        command = [sys.executable, str(ROOT / "infra/live.py"), *args]
        return subprocess.run(command, env=self.env, capture_output=True, text=True)

    def set_day(self, day: int) -> None:
        """What the world would have saved."""
        (self.dir / "saves").mkdir(parents=True, exist_ok=True)
        (self.dir / "memory").mkdir(exist_ok=True)
        for path in (self.dir / "saves/world.sqlite", self.dir / "memory/memory.sqlite"):
            db = sqlite3.connect(path)
            db.execute("CREATE TABLE IF NOT EXISTS world (day)")
            db.execute("DELETE FROM world")
            db.execute("INSERT INTO world VALUES (?)", (day,))
            db.commit()
            db.close()

    def day(self, folder: Path | None = None) -> int:
        return (
            sqlite3.connect((folder or self.dir) / "saves/world.sqlite").execute("SELECT day FROM world").fetchone()[0]
        )

    def current(self) -> str:
        return (self.dir / "current").resolve().name

    def backups(self, kind: str) -> list[Path]:
        folder = self.dir / "backups" / kind
        return sorted(folder.iterdir()) if folder.exists() else []

    def called(self) -> str:
        return self.calls.read_text() if self.calls.exists() else ""

    def last_change(self) -> str:
        """The last thing that started or stopped."""
        return [line for line in self.called().splitlines() if " start " in line or " stop " in line][-1]

    def pushed(self) -> str:
        return self.pushes.read_text() if self.pushes.exists() else ""


@pytest.fixture
def live(tmp_path: Path) -> Live:
    return Live(tmp_path)


@pytest.fixture
def running(live: Live) -> Live:
    """The first version runs, and the world is on day 7."""
    done = live.run("update", live.first)
    assert done.returncode == 0, done.stderr
    live.set_day(7)
    live.calls.unlink()
    return live


def test_the_first_version_starts(live):
    done = live.run("update", live.first)
    assert done.returncode == 0, done.stderr
    assert live.current() == live.first
    units = Path(live.env["HOME"]) / ".config/systemd/user"
    assert sorted(p.name for p in units.iterdir()) == sorted(UNITS)
    starts = [line for line in live.called().splitlines() if " start " in line]
    assert [line.split()[-1] for line in starts] == list(UNITS), "the brain before the world"


def test_an_update_backs_up_after_the_world_has_stopped(running):
    second = running.commit("second")
    done = running.run("update", second[:10])
    assert done.returncode == 0, done.stderr
    assert running.current() == second
    assert running.day() == 7
    assert [running.day(b) for b in running.backups("pre-update")] == [7]
    calls = running.called()
    assert (
        calls.index("stop godworld-live-world")
        < calls.index("daemon-reload")
        < calls.index("start godworld-live-brain")
    )
    assert running.pushed() == ""


def test_an_update_that_fails_goes_back_by_itself(running):
    second = running.commit("second")
    running.bad.write_text(second)
    done = running.run("update", second)
    assert done.returncode == 1
    assert "went back" in done.stderr
    assert running.current() == running.first
    assert running.day() == 7, "what the new version did to the world is undone"
    assert [running.day(b) for b in running.backups("failed-update")] == [999], "and kept to look at"
    assert "was undone" in running.pushed()
    assert running.last_change().endswith("start godworld-live-panel.service"), "the world goes on"
    third = running.commit("third")
    assert running.run("update", third).returncode == 0, "and the next one can come"


def test_when_even_the_old_version_fails_graeson_hears_it(running):
    second = running.commit("second")
    running.bad.write_text(f"{second} {running.first}")
    assert running.run("update", second).returncode == 1
    assert "LIVE WORLD DOWN" in running.pushed()


def test_a_backup_that_fails_stops_the_update_and_the_world_goes_on(running):
    (running.dir / "saves/world.sqlite").write_bytes(b"not a database at all" * 100)
    second = running.commit("second")
    done = running.run("update", second)
    assert done.returncode == 1
    assert running.current() == running.first
    assert running.last_change().endswith("start godworld-live-panel.service"), "the world goes on"
    assert running.backups("pre-update") == []


def test_a_full_disk_in_the_middle_never_leaves_the_world_stopped(running):
    second = running.commit("second")
    (running.dir / "backups").mkdir(exist_ok=True)
    (running.dir / "backups/pre-update").write_text("a file where a folder should be")
    done = running.run("update", second)
    assert done.returncode == 1
    assert "runs on" in done.stderr
    assert running.current() == running.first
    assert running.last_change().endswith("start godworld-live-panel.service")


def test_a_version_without_its_units_goes_back(running):
    (running.origin / "infra/systemd/godworld-live-brain.service").unlink()
    second = running.commit("second")
    assert running.run("update", second).returncode == 1
    assert running.current() == running.first
    assert running.day() == 7
    assert running.last_change().endswith("start godworld-live-panel.service")
    assert "was undone" in running.pushed()


def test_frozen_means_no_updates(running):
    assert running.run("freeze", "Graeson plays").returncode == 0
    second = running.commit("second")
    done = running.run("update", second)
    assert done.returncode == 1
    assert "Graeson plays" in done.stderr
    assert running.called() == ""
    assert "FROZEN" in running.run("status").stdout
    assert running.run("unfreeze").returncode == 0
    assert running.run("update", second).returncode == 0


def test_only_commits_of_main(running):
    running.git("switch", "-q", "-c", "other")
    other = running.commit("other")
    running.git("switch", "-q", "main")
    for commit in (other, "main", "--force", "0" * 40):
        assert running.run("update", commit).returncode in (1, 2), commit
    assert running.current() == running.first
    assert running.called() == ""


def test_hourly_backups_stay_in_steps(running):
    assert running.run("backup").returncode == 0
    made = running.backups("hourly")[0]
    assert [[b.name for b in running.backups(kind)] for kind in ("daily", "weekly", "monthly")] == [[made.name]] * 3
    for i in range(60):  # older ones, as if it had run for days
        shutil.copytree(made, made.parent / f"202001{i // 24 + 1:02d}T{i % 24:02d}0000Z")
    (made.parent / "mine").mkdir()
    running.set_day(8)
    os.rename(made, made.parent / "20200201T000000Z")
    assert running.run("backup").returncode == 0
    names = [b.name for b in running.backups("hourly")]
    assert len(names) == 48 + 1
    assert "mine" in names, "only what this script made is ever deleted"
    assert running.day(running.backups("hourly")[-2]) == 8
    assert len(running.backups("daily")) == 1, "one for each day"
    assert running.day(running.backups("daily")[0]) == 7


def test_a_failed_backup_is_told(running):
    (running.dir / "saves/world.sqlite").write_bytes(b"not a database at all" * 100)
    assert running.run("backup").returncode == 1
    assert "backup failed" in running.pushed()
    assert running.backups("hourly") == []


def test_restore_keeps_what_was_there(running):
    running.run("backup")
    old = running.backups("hourly")[0]
    running.set_day(20)
    done = running.run("restore", str(old))
    assert done.returncode == 0, done.stderr
    assert running.day() == 7
    assert [running.day(b) for b in running.backups("before-restore")] == [20]
    assert running.day(old) == 7, "the backup is still there"


def test_a_damaged_backup_is_never_restored(running):
    running.run("backup")
    old = running.backups("hourly")[0]
    (old / "saves/world.sqlite").write_bytes(b"not a database at all" * 100)
    running.calls.unlink(missing_ok=True)
    assert running.run("restore", str(old)).returncode == 1
    assert running.day() == 7
    assert running.called() == ""


def test_old_versions_go_but_never_the_last_two(running):
    commits = [running.first]
    for i in range(7):
        commits.append(running.commit(f"v{i}"))
        assert running.run("update", commits[-1]).returncode == 0
    left = {p.name for p in (running.dir / "versions").iterdir()}
    assert len(left) == 5
    assert set(commits[-2:]) <= left


def test_world_ping_says_what_is_wrong():
    done = subprocess.run(
        [sys.executable, ROOT / "infra/world_ping.py", "--client", "ws://127.0.0.1:9/v1/client", "--seconds", "1.5"],
        capture_output=True,
        text=True,
    )
    assert done.returncode == 1
    assert "nobody answers" in done.stderr


def test_the_real_world_never_idles():
    """Decision 0054: it runs at normal speed, watched or not."""
    unit = (Path(__file__).resolve().parents[2] / "infra/systemd/godworld-live-world.service").read_text()
    start = next(line for line in unit.splitlines() if line.startswith("ExecStart="))
    assert "--never-idle" in start.split()


def test_the_real_world_begins_as_a_shipwreck():
    unit = (ROOT / "infra/systemd/godworld-live-world.service").read_text()
    start = re.search(r"^ExecStart=.*--start (\w+)", unit, re.MULTILINE)
    assert start is not None, "it would begin as the village that's there already"
    assert start[1] == "shipwreck"
    assert (ROOT / f"content/starts/{start[1]}.json").is_file()
