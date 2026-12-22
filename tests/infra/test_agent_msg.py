"""Tests for infra/agent-msg.sh against a scratch mailbox."""

import getpass
import os
import queue
import subprocess
import threading
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[2] / "infra/agent-msg.sh"
# The test files are written by whoever runs the tests (`runner` in CI).
ENV = {**os.environ, "GODWORLD_MAIL_OWNERS": f"lead builder {getpass.getuser()}"}


def run(mailbox: Path, agent: str, *args: str, check: bool = True) -> subprocess.CompletedProcess:
    env = {**ENV, "GODWORLD_MAILBOX": str(mailbox), "GODWORLD_AGENT": agent}
    return subprocess.run([str(SCRIPT), *args], env=env, capture_output=True, text=True, check=check)


def test_send_then_read_files_the_message(tmp_path):
    box = tmp_path / "mailbox"
    run(box, "lead", "send", "builder", "builder: please take #63 next")
    assert "please take #63 next" in run(box, "builder", "list").stdout
    out = run(box, "builder", "read").stdout
    assert "from: lead" in out and "please take #63 next" in out
    assert run(box, "builder", "read").stdout.strip() == "agent-msg: no new messages"
    assert len(list((box / "builder/cur").iterdir())) == 1


def test_messages_go_only_to_the_addressee(tmp_path):
    box = tmp_path / "mailbox"
    run(box, "builder", "send", "lead", "@lead: question on #21")
    assert "no new messages" in run(box, "builder", "list").stdout
    assert "question on #21" in run(box, "lead", "list").stdout


def test_bad_sends_fail(tmp_path):
    box = tmp_path / "mailbox"
    assert run(box, "lead", "send", "lead", "hi", check=False).returncode != 0
    assert run(box, "lead", "send", "somebody", "hi", check=False).returncode != 0
    assert run(box, "lead", "send", "builder", "", check=False).returncode != 0
    assert run(box, "stranger", "list", check=False).returncode != 0


def test_watch_prints_each_new_message_once(tmp_path):
    box = tmp_path / "mailbox"
    run(box, "lead", "send", "builder", "one")
    env = {**ENV, "GODWORLD_MAILBOX": str(box), "GODWORLD_AGENT": "builder", "GODWORLD_MAIL_POLL": "0.2"}
    proc = subprocess.Popen([str(SCRIPT), "watch"], env=env, stdout=subprocess.PIPE, text=True)
    lines: queue.Queue[str] = queue.Queue()
    threading.Thread(target=lambda: [lines.put(line) for line in proc.stdout], daemon=True).start()
    try:
        first = lines.get(timeout=10)  # a hang fails here instead of stalling CI
        run(box, "lead", "send", "builder", "two")
        second = lines.get(timeout=10)
    finally:
        proc.kill()
    assert first.startswith("MAIL ") and second.startswith("MAIL ") and first != second


def test_a_message_from_an_untrusted_owner_is_ignored(tmp_path):
    box = tmp_path / "mailbox"
    run(box, "lead", "send", "builder", "do something odd")
    env = {**os.environ, "GODWORLD_MAILBOX": str(box), "GODWORLD_AGENT": "builder", "GODWORLD_MAIL_OWNERS": "nobody"}
    r = subprocess.run([str(SCRIPT), "read"], env=env, capture_output=True, text=True)
    assert "do something odd" not in r.stdout
    assert "ignoring" in r.stderr


def test_lead_can_write_to_everyone(tmp_path):
    me = getpass.getuser()
    pc = tmp_path / "pc"
    for name in ("artist", "gemini"):
        (pc / name).mkdir(parents=True)
    env = {
        "PATH": "/usr/bin:/bin",
        "GODWORLD_MAILBOX": str(tmp_path / "mailbox"),
        "GODWORLD_AGENT": "lead",
        "GODWORLD_PC_MAIL": str(pc),
        "GODWORLD_PC_MAIL_LEAD": me,
    }
    done = subprocess.run([SCRIPT, "send", "everyone", "good night"], env=env, capture_output=True, text=True)
    assert done.returncode == 0, done.stderr
    boxes = [tmp_path / "mailbox/builder/new", pc / "artist/in/new", pc / "gemini/in/new"]
    assert ["good night" in next(box.iterdir()).read_text() for box in boxes] == [True] * 3
    assert subprocess.run([SCRIPT, "send", "everyone", "hi"], env=env | {"GODWORLD_AGENT": "builder"}).returncode != 0


def test_everyone_is_told_who_it_didnt_reach(tmp_path):
    pc = tmp_path / "pc"
    (pc / "artist").mkdir(parents=True)
    env = {
        "PATH": "/usr/bin:/bin",
        "GODWORLD_MAILBOX": str(tmp_path / "mailbox"),
        "GODWORLD_AGENT": "lead",
        "GODWORLD_PC_MAIL": str(pc),
        "GODWORLD_PC_MAIL_LEAD": "somebody_else",
    }
    done = subprocess.run([SCRIPT, "send", "everyone", "hi"], env=env, capture_output=True, text=True)
    assert done.returncode != 0
    assert "didn't reach: artist" in done.stderr
    assert "sent to builder" in done.stdout
