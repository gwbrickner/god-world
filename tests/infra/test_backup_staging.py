"""infra/backup-staging.sh and restore-staging.sh in a throwaway home folder, with a fake systemctl and notify.sh."""

import re
import shutil
import sqlite3
import subprocess
from pathlib import Path

import pytest
from test_auto_deploy_staging import AutoDeploy
from test_deploy_staging import ROOT

NAME = re.compile(r"20\d{6}T\d{6}Z")


def write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with sqlite3.connect(path) as db:
        db.execute("CREATE TABLE IF NOT EXISTS t(text)")
        db.execute("DELETE FROM t")
        db.execute("INSERT INTO t VALUES (?)", (text,))
    db.close()


def read(path: Path) -> str:
    db = sqlite3.connect(path)
    try:
        return db.execute("SELECT text FROM t").fetchone()[0]
    finally:
        db.close()


class Home:
    def __init__(self, tmp: Path):
        self.staging = tmp / "home/godworld-staging"
        self.save = self.staging / "saves/abc.sqlite"
        self.memory = self.staging / "memory/memory.sqlite"
        self.calls = tmp / "calls.log"
        self.infra = tmp / "infra"
        self.infra.mkdir()
        for script in ("backup-staging.sh", "restore-staging.sh"):
            shutil.copy(ROOT / "infra" / script, self.infra)
        fake_bin = tmp / "bin"
        fake_bin.mkdir()
        self.fake(self.infra / "notify.sh", f'echo "notify $@" >> {self.calls}')
        self.fake(
            fake_bin / "systemctl",
            f'echo "$@" >> {self.calls}\ncase "$*" in *is-active*) exit "${{FAKE_ACTIVE:-0}}" ;; esac',
        )
        self.fake(fake_bin / "python3", f'echo "copy $2" >> {self.calls}\nexec /usr/bin/python3 "$@"')
        self.env = {"PATH": f"{fake_bin}:/usr/bin:/bin", "HOME": str(tmp / "home"), "GODWORLD_DEPLOY_WAIT": "0"}
        write(self.save, "world 1")
        write(self.memory, "memory 1")

    def fake(self, path: Path, body: str) -> None:
        path.write_text(f"#!/bin/sh\n{body}\n")
        path.chmod(0o755)

    def run(self, script: str, *args: object, **env: str) -> subprocess.CompletedProcess:
        command = [self.infra / script, *map(str, args)]
        return subprocess.run(command, env={**self.env, **env}, capture_output=True, text=True)

    def backups(self, kind: str) -> list[Path]:
        folder = self.staging / "backups" / kind
        return sorted(folder.iterdir()) if folder.exists() else []

    def said(self) -> list[str]:
        return self.calls.read_text().splitlines() if self.calls.exists() else []


@pytest.fixture
def home(tmp_path: Path) -> Home:
    return Home(tmp_path)


def test_a_backup_holds_the_world_and_its_memories(home):
    r = home.run("backup-staging.sh", "daily")
    assert r.returncode == 0, r.stderr
    [backup] = home.backups("daily")
    assert NAME.fullmatch(backup.name)
    assert read(backup / "saves/abc.sqlite") == "world 1"
    assert read(backup / "memory/memory.sqlite") == "memory 1"
    # Memories newer than the world are dropped when they meet again. Missing ones can't be made up.
    assert home.said() == [f"copy {home.save}", f"copy {home.memory}"]


@pytest.mark.parametrize("journal", ["DELETE", "WAL"])
def test_a_backup_in_the_middle_of_a_write_has_only_what_was_saved(home, journal):
    writer = sqlite3.connect(home.save, isolation_level=None)
    writer.execute(f"PRAGMA journal_mode={journal}")
    writer.execute("UPDATE t SET text = 'world 2'")
    writer.execute("BEGIN IMMEDIATE")
    writer.execute("UPDATE t SET text = 'half written'")
    r = home.run("backup-staging.sh", "daily")
    writer.execute("COMMIT")
    writer.close()
    assert r.returncode == 0, r.stderr
    assert read(home.backups("daily")[0] / "saves/abc.sqlite") == "world 2"
    assert read(home.save) == "half written", "the running world isn't disturbed"


@pytest.mark.parametrize(("kind", "keep"), [("daily", 7), ("pre-deploy", 5)])
def test_only_the_newest_are_kept_and_nothing_else_is_touched(home, kind, keep):
    folder = home.staging / "backups" / kind
    old = [folder / f"202601{day:02d}T040000Z" for day in range(1, 10)]
    for backup in old:
        write(backup / "saves/abc.sqlite", "old")
    by_hand = [folder / "keep-me", home.staging / "backups/v2-before-171.sqlite"]
    for path in by_hand:
        path.write_text("by hand")
    assert home.run("backup-staging.sh", kind).returncode == 0
    left = [path for path in home.backups(kind) if NAME.fullmatch(path.name)]
    assert len(left) == keep
    assert left[:-1] == old[-(keep - 1) :]
    assert all(path.exists() for path in by_hand)


def test_a_world_without_memories_or_no_world_yet_is_fine(home):
    home.memory.unlink()
    assert home.run("backup-staging.sh", "daily").returncode == 0
    home.save.unlink()
    r = home.run("backup-staging.sh", "pre-deploy")
    assert r.returncode == 0 and "no world" in r.stdout
    assert len(home.backups("daily")) == 1 and home.backups("pre-deploy") == []


def test_a_failed_backup_leaves_nothing_behind_and_the_nightly_one_is_pushed(home):
    home.run("backup-staging.sh", "daily")
    before = home.backups("daily")
    home.memory.write_bytes(b"not a database, and long enough to be read as one" * 100)
    for kind in ("daily", "pre-deploy"):
        assert home.run("backup-staging.sh", kind).returncode != 0
    assert home.backups("daily") == before and home.backups("pre-deploy") == []
    pushes = [line for line in home.said() if line.startswith("notify")]
    assert len(pushes) == 1 and pushes[0].startswith("notify blocked staging backup failed")
    # The real notify.sh takes it. A dry run sends nothing.
    message, link = pushes[0].removeprefix("notify blocked ").rsplit(" ", 1)
    topic = home.staging / "topic"
    topic.write_text("test")
    r = subprocess.run(
        [ROOT / "infra/notify.sh", "blocked", message, link, "--dry-run"],
        env={**home.env, "GODWORLD_NTFY_TOPIC_FILE": str(topic)},
        capture_output=True,
        text=True,
    )
    assert r.returncode == 0, r.stderr


def test_a_restore_puts_both_back_and_keeps_what_was_there(home):
    home.run("backup-staging.sh", "daily")
    write(home.save, "world 2")
    write(home.memory, "memory 2")
    home.memory.with_name("memory.sqlite-wal").touch()  # belongs to the old one only
    home.calls.unlink()
    r = home.run("restore-staging.sh", home.backups("daily")[0])
    assert r.returncode == 0, r.stderr
    assert read(home.save) == "world 1" and read(home.memory) == "memory 1"
    assert [path.name for path in home.memory.parent.iterdir()] == ["memory.sqlite"]
    [kept] = home.backups("before-restore")
    assert read(kept / "saves/abc.sqlite") == "world 2" and read(kept / "memory/memory.sqlite") == "memory 2"
    calls = [line.removeprefix("--user ") for line in home.said() if "--user" in line]
    assert calls[:4] == [
        "stop godworld-staging.service",
        "stop godworld-brain.service",
        "start godworld-brain.service",
        "start godworld-staging.service",
    ]
    assert not list(home.staging.glob(".restore*"))


def test_a_bad_backup_is_refused_before_anything_stops(home, tmp_path):
    damaged = tmp_path / "damaged"
    write(damaged / "saves/abc.sqlite", "x" * 50_000)
    data = bytearray((damaged / "saves/abc.sqlite").read_bytes())
    data[4096:12288] = b"\xff" * 8192
    (damaged / "saves/abc.sqlite").write_bytes(data)
    for folder in (damaged, tmp_path / "missing", home.staging / "memory"):
        r = home.run("restore-staging.sh", folder)
        assert r.returncode == 1, folder
    assert not any("--user" in line for line in home.said())
    assert read(home.save) == "world 1"
    assert not list(home.staging.glob(".restore*"))


def test_a_restored_world_that_does_not_start_is_reported(home):
    home.run("backup-staging.sh", "daily")
    r = home.run("restore-staging.sh", home.backups("daily")[0], FAKE_ACTIVE="3")
    assert r.returncode == 1 and "isn't running" in r.stderr


def test_wrong_use_is_rejected(home):
    assert home.run("backup-staging.sh").returncode == 2
    assert home.run("backup-staging.sh", "weekly").returncode == 2
    assert home.run("restore-staging.sh").returncode == 2


def test_each_deploy_makes_a_backup_first_and_needs_it(tmp_path):
    staging = AutoDeploy(tmp_path)
    folder = staging.home / "godworld-staging"
    write(folder / "saves/abc.sqlite", "world 1")
    assert staging.check().returncode == 0
    assert not (folder / "backups").exists(), "nothing to deploy"
    staging.commit("second")
    assert staging.check().returncode == 0
    [backup] = (folder / "backups/pre-deploy").iterdir()
    assert read(backup / "saves/abc.sqlite") == "world 1"

    before = staging.git(staging.repo, "rev-parse", "HEAD")
    staging.calls.unlink()
    staging.commit("third")
    (folder / "saves/abc.sqlite").write_bytes(b"not a database" * 100)
    for _ in range(2):
        assert staging.check().returncode == 1, "tried again each time"
    assert staging.git(staging.repo, "rev-parse", "HEAD") == before
    assert staging.systemctl_calls() == ""
    assert len(staging.sent()) == 1


def test_the_timer_runs_the_script_from_the_staging_checkout():
    units = ROOT / "infra/systemd"
    service = (units / "godworld-staging-backup.service").read_text().splitlines()
    assert "ExecStart=%h/godworld-staging/repo/infra/backup-staging.sh daily" in service
    timer = (units / "godworld-staging-backup.timer").read_text().splitlines()
    assert "OnCalendar=*-*-* 04:00:00" in timer and "Persistent=true" in timer
