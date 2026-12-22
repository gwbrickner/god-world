"""infra/live_watch.py and infra/pull-live-backups.sh."""

import argparse
import asyncio
import json
import os
import subprocess
import sys
import threading
from datetime import UTC, datetime
from pathlib import Path

import pytest
import websockets

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "infra"))

import live_watch  # noqa: E402


def test_a_problem_is_pushed_the_second_time_once_and_when_it_is_over():
    said = []
    state = {}
    for found in ([], ["a"], ["a"], ["a"], ["a", "b"], ["b"], ["b"], [], []):
        state, pushes = live_watch.news(state, found)
        said.append(pushes)
    assert said == [
        [],
        [],
        ["LIVE WORLD: a"],
        [],
        [],
        ["LIVE WORLD: b", "live world is fine again (it was: a)"],
        [],
        ["live world is fine again (it was: b)"],
        [],
    ]


def test_a_restart_of_a_minute_wakes_nobody():
    state, first = live_watch.news({}, ["the world doesn't answer"])
    _, second = live_watch.news(state, [])
    assert first == second == []


def test_a_push_that_fails_is_tried_again(tmp_path, monkeypatch):
    monkeypatch.setattr(live_watch, "find", lambda args: ["a"])
    args = argparse.Namespace(live=tmp_path)
    sent = []
    works = iter([False, True])

    def send(kind: str, text: str) -> bool:
        sent.append((kind, text))
        return next(works)

    for _ in range(5):
        live_watch.watch(args, send)
    assert sent == [("blocked", "LIVE WORLD: a")] * 2


class FakeWorld:
    """Sends snapshots with these ticks, a tenth of a second apart, and then nothing."""

    def __init__(self, ticks: list[int]):
        self.ticks = ticks
        self.started = threading.Event()
        threading.Thread(target=lambda: asyncio.run(self.serve()), daemon=True).start()
        assert self.started.wait(5)

    async def serve(self) -> None:
        async def one(ws) -> None:
            assert json.loads(await ws.recv())["body"]["kind"] == "watcher"
            for tick in self.ticks:
                await ws.send(json.dumps({"type": "snapshot", "tick": tick, "body": {}}))
                await asyncio.sleep(0.1)
            await asyncio.sleep(10)

        async with websockets.serve(one, "127.0.0.1", 0) as server:
            self.url = f"ws://127.0.0.1:{server.sockets[0].getsockname()[1]}"
            self.started.set()
            await asyncio.sleep(30)


@pytest.mark.parametrize(
    ("ticks", "problem"),
    [([5, 6, 7, 8, 9], ""), ([5, 5, 5], "time stands still in the world"), ([5, 6], "the world falls behind")],
)
def test_time_has_to_go_on_fast_enough(monkeypatch, ticks, problem):
    monkeypatch.setattr(live_watch, "SECONDS_PER_TICK", 0.25)  # so about 5 while it looks
    assert live_watch.world_problem(FakeWorld(ticks).url, 1.2) == problem


def test_a_world_that_is_gone():
    assert live_watch.world_problem("ws://127.0.0.1:9", 1) == "the world doesn't answer"


def test_an_old_backup_or_none(tmp_path):
    now = datetime(2027, 1, 2, 12, 0, tzinfo=UTC)
    assert live_watch.backup_problem(tmp_path, now) == "there's no backup"
    (tmp_path / "backups/hourly/20270102T080000Z").mkdir(parents=True)
    assert live_watch.backup_problem(tmp_path, now) == "the last backup is too old"
    (tmp_path / "backups/hourly/20270102T110700Z").mkdir()
    assert live_watch.backup_problem(tmp_path, now) == ""


class Copies:
    def __init__(self, tmp: Path):
        self.live = tmp / "live"
        self.to = tmp / "copies"
        self.pushes = tmp / "pushes.log"
        self.infra = tmp / "repo/infra"
        for folder in (self.infra, tmp / "repo/sim"):
            folder.mkdir(parents=True)
        self.script(self.infra / "notify.sh", f'#!/bin/sh\necho "$2" >> {self.pushes}\n')
        (self.infra / "pull-live-backups.sh").write_text((ROOT / "infra/pull-live-backups.sh").read_text())
        (self.infra / "pull-live-backups.sh").chmod(0o755)
        # rsync over a folder: the last two arguments are from and to.
        self.script(
            tmp / "rsync",
            "#!/bin/sh\nfor a; do from=$to; to=$a; done\nfrom=${from#*:godworld-live/}\n"
            f'[ -d "{self.live}/$from" ] || exit 23\ncp -rn "{self.live}/$from". "$to"\n',
        )
        self.script(tmp / "godot", '#!/bin/sh\nfor a; do last=$a; done\ngrep -q fine "$last/world.sqlite"\n')
        self.env = {
            "PATH": "/usr/bin:/bin",
            "HOME": str(tmp),
            "GODWORLD_LIVE_COPIES": str(self.to),
            "GODWORLD_RSYNC": str(tmp / "rsync"),
            "GODOT": str(tmp / "godot"),
        }
        for kind in ("daily", "weekly", "monthly", "pre-update"):
            (self.live / "backups" / kind).mkdir(parents=True)

    def script(self, path: Path, text: str) -> None:
        path.write_text(text)
        path.chmod(0o755)

    def backup(self, name: str, text: str) -> Path:
        folder = self.live / "backups/daily" / name
        (folder / "saves").mkdir(parents=True)
        (folder / "saves/world.sqlite").write_text(text)
        return folder

    def run(self, *args: str) -> subprocess.CompletedProcess:
        return subprocess.run(
            [self.infra / "pull-live-backups.sh", *args], env=self.env, capture_output=True, text=True
        )


@pytest.fixture
def copies(tmp_path: Path) -> Copies:
    return Copies(tmp_path)


def test_the_newest_copy_opens_and_what_was_deleted_there_stays_here(copies):
    old = copies.backup("20270101T000700Z", "fine")
    assert copies.run("--test").returncode == 0
    os.rename(old, copies.live / "gone")
    copies.backup("20270102T000700Z", "fine")
    done = copies.run("--test")
    assert done.returncode == 0, done.stderr
    assert "20270102T000700Z opens and runs" in done.stdout
    assert sorted(p.name for p in (copies.to / "daily").iterdir()) == ["20270101T000700Z", "20270102T000700Z"]
    assert not copies.pushes.exists()


def test_a_copy_that_does_not_open_is_told(copies):
    copies.backup("20270102T000700Z", "broken")
    assert copies.run("--test").returncode == 1
    assert "doesn't open" in copies.pushes.read_text()


def test_a_live_server_that_does_not_answer_is_told(copies):
    os.rename(copies.live, copies.live.parent / "away")
    assert copies.run().returncode == 1
    assert copies.pushes.exists()
