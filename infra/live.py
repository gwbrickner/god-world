#!/usr/bin/env python3
"""Updates and backups of the real, permanent world (#386, decisions 0037 and 0054).

    infra/live.py update <commit>       # a commit of main that staging has run
    infra/live.py backup                # hourly, by godworld-live-backup.timer
    infra/live.py restore <folder>      # after a crash or a bug only: the world has no rewind
    infra/live.py freeze ["why"]        # no updates until unfreeze
    infra/live.py unfreeze
    infra/live.py status

Runs on the live server, with nothing but Python and git. Everything is in ~/godworld-live:
versions/<commit>/ (each version whole, `current` points to the one that runs), saves/, memory/,
thoughts/ and backups/<kind>/<UTC time>/.

An update works, or everything goes back by itself: the new version is made ready while the old one
runs, the world stops and saves, that save is copied, the new version starts, and then it has to
prove that time goes on in it (world_ping.py). If it doesn't, the old version comes back with
the copy from right before, and Graeson's phone gets a push. What the failed version left behind is
kept in backups/failed-update/.
"""

import argparse
import contextlib
import fcntl
import os
import re
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import time
from collections.abc import Iterator
from datetime import UTC, datetime, timedelta
from pathlib import Path

LIVE = Path(os.environ.get("GODWORLD_LIVE_DIR") or Path.home() / "godworld-live")
SOURCE = LIVE / "source"  # a clone that only fetches
VERSIONS = LIVE / "versions"
CURRENT = LIVE / "current"
BACKUPS = LIVE / "backups"
FROZEN = LIVE / "frozen"
UNIT_DIR = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "systemd/user"

WORLD = "godworld-live-world.service"
BRAIN = "godworld-live-brain.service"
PANEL = "godworld-live-panel.service"
UNITS = (BRAIN, WORLD, PANEL)  # in the order they start: the world dials the brain
STATE = ("saves", "memory")  # what a backup has

REPO_URL = "https://github.com/gwbrickner/god-world"
# How many of each kind stay. The first backup of a day, week and month is also kept as that.
KEEP = {"hourly": 48, "daily": 14, "weekly": 8, "monthly": 24, "pre-update": 10}
KEEP_VERSIONS = 5
STAMP = "%Y%m%dT%H%M%SZ"
IS_STAMP = re.compile(r"\d{8}T\d{6}Z")


class LiveError(Exception):
    """Something that stops this command. The message says what state things are in."""


def say(text: str) -> None:
    print(f"live: {text}", flush=True)


def run(*command: str | Path, cwd: Path | None = None) -> str:
    result = subprocess.run([str(part) for part in command], cwd=cwd, capture_output=True, text=True)
    if result.returncode != 0:
        raise LiveError(f"`{' '.join(map(str, command))}` failed: {(result.stderr or result.stdout).strip()[-500:]}")
    return result.stdout.strip()


def systemctl(*args: str) -> None:
    run("systemctl", "--user", *args)


def push(summary: str) -> None:
    """To Graeson's phone. A push that can't be sent never stops anything."""
    script = CURRENT / "infra/notify.sh"
    with contextlib.suppress(OSError):
        subprocess.run([str(script), "blocked", summary[:200], f"{REPO_URL}/blob/main/infra/README.md"], check=False)


@contextlib.contextmanager
def alone() -> Iterator[None]:
    """One command at a time, so that a backup never copies in the middle of an update."""
    LIVE.mkdir(parents=True, exist_ok=True)
    with (LIVE / "lock").open("w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            raise LiveError("another live.py is at work; nothing was changed") from None
        yield


# Backups


def copy_database(source: Path, target: Path) -> None:
    """SQLite's online copy, so nothing has to stop, and then a look at whether it's whole."""
    old = sqlite3.connect(source.absolute().as_uri() + "?mode=ro", uri=True, timeout=30)
    new = sqlite3.connect(target)
    try:
        old.backup(new)
        found = new.execute("PRAGMA integrity_check").fetchone()[0]
    except sqlite3.Error as error:
        raise LiveError(f"can't copy {source}: {error}") from None
    finally:
        new.close()
        old.close()
    if found != "ok":
        raise LiveError(f"the copy of {source} is damaged: {found}")


def folders(kind: str) -> list[Path]:
    """The backups of a kind, oldest first. Only folders that this script made."""
    parent = BACKUPS / kind
    return sorted(p for p in parent.iterdir() if p.is_dir() and IS_STAMP.fullmatch(p.name)) if parent.is_dir() else []


def free_stamp(parent: Path) -> Path:
    """A folder for now. Two in the same second would be in each other's way."""
    while (folder := parent / datetime.now(UTC).strftime(STAMP)).exists():
        time.sleep(0.2)
    return folder


def make_backup(kind: str) -> Path | None:
    """The world first: when it connects, the brain forgets whatever is newer than the world."""
    if not list((LIVE / "saves").glob("*.sqlite")):
        return None
    parent = BACKUPS / kind
    parent.mkdir(parents=True, exist_ok=True)
    partial = Path(tempfile.mkdtemp(prefix=".partial-", dir=parent))
    try:
        for name in STATE:
            (partial / name).mkdir()
            for database in sorted((LIVE / name).glob("*.sqlite")):
                copy_database(database, partial / name / database.name)
        made = free_stamp(parent)
        partial.rename(made)
    except BaseException:
        shutil.rmtree(partial)
        raise
    return made


def period(kind: str, stamp: str) -> str:
    day = datetime.strptime(stamp, STAMP).replace(tzinfo=UTC)
    return day.strftime({"daily": "%Y-%m-%d", "weekly": "%G-W%V", "monthly": "%Y-%m"}[kind])


def keep_in_steps(made: Path) -> None:
    """The first backup of a day, a week and a month stays longer. As hard links, so it takes no room twice."""
    for kind in ("daily", "weekly", "monthly"):
        if any(period(kind, old.name) == period(kind, made.name) for old in folders(kind)):
            continue
        (BACKUPS / kind).mkdir(exist_ok=True)
        shutil.copytree(made, BACKUPS / kind / made.name, copy_function=os.link)


def prune() -> None:
    for kind, count in KEEP.items():
        for old in folders(kind)[:-count]:
            shutil.rmtree(old)
            say(f"deleted {old}")


def backup() -> None:
    made = make_backup("hourly")
    if made is None:
        say("no world to back up yet")
        return
    keep_in_steps(made)
    prune()
    say(f"made {made}")


# Which version runs


def install(version: Path) -> None:
    """Lets everything point to a version. Nothing starts here."""
    UNIT_DIR.mkdir(parents=True, exist_ok=True)
    for unit in UNITS:
        shutil.copy(version / "infra/systemd" / unit, UNIT_DIR / unit)
    link = LIVE / ".current-new"
    link.unlink(missing_ok=True)
    link.symlink_to(version)
    link.rename(CURRENT)  # at once: there's always a current one
    systemctl("daemon-reload")


def stop() -> None:
    """The world first: it saves as it stops, and the brain can still hear from it."""
    for unit in reversed(UNITS):
        systemctl("stop", unit)


def start() -> None:
    for unit in UNITS:
        systemctl("enable", "--quiet", unit)
        systemctl("reset-failed", unit)
        systemctl("start", unit)


def problem_with(version: Path) -> str:
    """Whether everything runs and time goes on in the world. "" if it does."""
    ping = os.environ.get("GODWORLD_LIVE_PING")
    uv = Path.home() / ".local/bin/uv"
    command = [ping] if ping else [str(uv), "run", "--frozen", "--quiet", "python", "infra/world_ping.py"]
    result = subprocess.run(command, cwd=version, capture_output=True, text=True)
    if result.returncode != 0:
        return (result.stderr or result.stdout).strip()[-300:] or "the world doesn't answer"
    for unit in UNITS:
        if subprocess.run(["systemctl", "--user", "is-active", "--quiet", unit]).returncode != 0:
            return f"{unit} isn't running"
    return ""


def prepare(commit: str) -> Path:
    """The new version, whole and ready, while the old one still runs."""
    if not re.fullmatch(r"[0-9a-f]{7,40}", commit):
        raise LiveError(f"{commit!r} isn't a commit")
    if not SOURCE.is_dir():
        run("git", "clone", "--quiet", os.environ.get("GODWORLD_LIVE_ORIGIN", REPO_URL + ".git"), SOURCE)
    run("git", "fetch", "--quiet", "origin", "main", cwd=SOURCE)
    full = run("git", "rev-parse", "--verify", "--quiet", f"{commit}^{{commit}}", cwd=SOURCE)
    if subprocess.run(["git", "merge-base", "--is-ancestor", full, "origin/main"], cwd=SOURCE).returncode != 0:
        raise LiveError(f"{commit} isn't on main; nothing was changed")
    version = VERSIONS / full
    if not version.is_dir():
        VERSIONS.mkdir(exist_ok=True)
        run("git", "worktree", "prune", cwd=SOURCE)
        run("git", "worktree", "add", "--quiet", "--detach", version, full, cwd=SOURCE)
    run(os.environ.get("GODWORLD_UV", str(Path.home() / ".local/bin/uv")), "sync", "--frozen", "--quiet", cwd=version)
    return version


def put_back(folder: Path) -> None:
    """The state of a backup, copied so that the backup stays."""
    for name in STATE:
        shutil.rmtree(LIVE / name, ignore_errors=True)
        shutil.copytree(folder / name, LIVE / name)


def set_aside(kind: str) -> Path:
    """Keeps what's there now. Never deleted by itself."""
    aside = free_stamp(BACKUPS / kind)
    aside.mkdir(parents=True)
    for name in STATE:
        if (LIVE / name).is_dir():
            shutil.copytree(LIVE / name, aside / name)
    return aside


def update(commit: str) -> None:
    if FROZEN.exists():
        raise LiveError(f"frozen: {FROZEN.read_text().strip() or 'no reason given'}. Nothing was changed")
    new = prepare(commit)
    old = CURRENT.resolve() if CURRENT.is_symlink() else None
    if old == new:
        say(f"{new.name[:7]} runs already")
        return
    for name in (*STATE, "thoughts"):
        (LIVE / name).mkdir(exist_ok=True)
    before: Path | None = None
    if old is not None:
        stop()
        try:
            before = make_backup("pre-update")
        except Exception as error:  # whatever it is, the world has to go on
            start()
            raise LiveError(f"no backup, so no update: {error}. {old.name[:7]} runs on") from error
    try:
        install(new)
        start()
        problem = problem_with(new)
    except Exception as error:  # here too: whatever it is, go back
        problem = str(error) or repr(error)
    if not problem:
        say(f"running {new.name[:7]}")
        prune()
        prune_versions(new, old)
        return
    if old is None:
        with contextlib.suppress(LiveError):
            stop()
        raise LiveError(f"the first version didn't start: {problem}")
    go_back(old, before, new, problem)


def go_back(old: Path, before: Path | None, new: Path, problem: str) -> None:
    say(f"{new.name[:7]} doesn't work: {problem}")
    for unit in reversed(UNITS):  # one that never started can't be stopped, and that's fine
        with contextlib.suppress(LiveError):
            systemctl("stop", unit)
    try:
        aside = str(set_aside("failed-update"))
    except OSError as error:  # a full disk, say. Going back matters more than keeping it.
        aside = f"lost ({error})"
    if before is not None:
        put_back(before)
    install(old)
    start()
    still = problem_with(old)
    if still:
        push(f"LIVE WORLD DOWN: update {new.name[:7]} failed, and {old.name[:7]} doesn't start again")
        raise LiveError(f"{old.name[:7]} is back but doesn't work either: {still}")
    push(f"live update {new.name[:7]} failed and was undone. The world goes on as before")
    raise LiveError(f"went back to {old.name[:7]}, the world goes on as before. What was left is in {aside}")


def prune_versions(*needed: Path | None) -> None:
    """By age, and never the one that runs or the one before it."""
    others = sorted((p for p in VERSIONS.iterdir() if p not in needed), key=lambda p: p.stat().st_mtime)
    for version in others[: max(len(others) - (KEEP_VERSIONS - 2), 0)]:
        run("git", "worktree", "remove", "--force", version, cwd=SOURCE)


def restore(folder: Path) -> None:
    folder = folder.resolve()
    saves = list((folder / "saves").glob("*.sqlite"))
    if len(saves) != 1:
        raise LiveError(f"{folder} should hold one world in saves/, but has {len(saves)}; nothing was changed")
    for database in [*saves, *(folder / "memory").glob("*.sqlite")]:
        try:
            found = sqlite3.connect(database).execute("PRAGMA integrity_check").fetchone()[0]
        except sqlite3.Error as error:
            found = str(error)
        if found != "ok":
            raise LiveError(f"{database} is damaged: {found}; nothing was changed")
    stop()
    try:
        aside = set_aside("before-restore")
    except OSError as error:
        start()
        raise LiveError(f"can't keep what's there now: {error}. Nothing was changed") from error
    put_back(folder)
    start()
    problem = problem_with(CURRENT.resolve())
    if problem:
        raise LiveError(f"restored {folder}, but: {problem}. What was there before is in {aside}")
    say(f"restored {folder}. What was there before is in {aside}")


def status() -> None:
    say(f"version {CURRENT.resolve().name[:7]}" if CURRENT.is_symlink() else "no version yet")
    if FROZEN.exists():
        say(f"FROZEN: {FROZEN.read_text().strip() or 'no reason given'}")
    newest = folders("hourly")[-1:]
    if newest:
        age = datetime.now(UTC) - datetime.strptime(newest[0].name, STAMP).replace(tzinfo=UTC)
        say(f"newest backup {newest[0].name}, {age // timedelta(minutes=1)} min old")
    for kind in KEEP:
        say(f"{len(folders(kind))} {kind}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("update").add_argument("commit")
    commands.add_parser("backup")
    commands.add_parser("restore").add_argument("folder", type=Path)
    commands.add_parser("freeze").add_argument("why", nargs="?", default="")
    commands.add_parser("unfreeze")
    commands.add_parser("status")
    args = parser.parse_args()
    try:
        if args.command == "status":
            status()
            return 0
        with alone():
            if args.command == "update":
                update(args.commit)
            elif args.command == "backup":
                try:
                    backup()
                except (LiveError, OSError) as error:
                    push("the live world's backup failed; see journalctl --user -u godworld-live-backup")
                    raise LiveError(f"no backup: {error}") from error
            elif args.command == "restore":
                restore(args.folder)
            elif args.command == "freeze":
                FROZEN.write_text(args.why + "\n")
                say("frozen: no updates until unfreeze")
            else:
                FROZEN.unlink(missing_ok=True)
                say("updates may come again")
    except (LiveError, OSError) as error:
        print(f"live: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
