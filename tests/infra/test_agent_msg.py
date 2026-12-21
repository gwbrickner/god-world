"""Tests for infra/agent-msg.sh against a scratch mailbox."""

import os
import subprocess
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[2] / "infra/agent-msg.sh"


def run(mailbox: Path, agent: str, *args: str, check: bool = True) -> subprocess.CompletedProcess:
    env = {**os.environ, "GODWORLD_MAILBOX": str(mailbox), "GODWORLD_AGENT": agent}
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
    assert run(box, "lead", "send", "graeson", "hi", check=False).returncode != 0
    assert run(box, "lead", "send", "builder", "", check=False).returncode != 0
    assert run(box, "stranger", "list", check=False).returncode != 0


def test_watch_prints_each_new_message_once(tmp_path):
    box = tmp_path / "mailbox"
    run(box, "lead", "send", "builder", "one")
    env = {**os.environ, "GODWORLD_MAILBOX": str(box), "GODWORLD_AGENT": "builder", "GODWORLD_MAIL_POLL": "0.2"}
    proc = subprocess.Popen([str(SCRIPT), "watch"], env=env, stdout=subprocess.PIPE, text=True)
    try:
        first = proc.stdout.readline()
        run(box, "lead", "send", "builder", "two")
        second = proc.stdout.readline()
    finally:
        proc.kill()
    assert first.startswith("MAIL ") and second.startswith("MAIL ") and first != second
