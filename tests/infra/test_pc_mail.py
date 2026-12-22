"""infra/pc-mail.sh: what an agent on the PC can do over SSH, and what it can't (#305)."""

import getpass
import subprocess
import time
from pathlib import Path

import pytest

SCRIPT = Path(__file__).resolve().parents[2] / "infra/pc-mail.sh"


@pytest.fixture
def box(tmp_path: Path) -> Path:
    (tmp_path / "mail/artist").mkdir(parents=True)
    return tmp_path / "mail"


def env(box: Path, **more: str) -> dict[str, str]:
    me = getpass.getuser()
    return {
        "PATH": "/usr/bin:/bin",
        "GODWORLD_PC_MAIL": str(box),
        "GODWORLD_PC_MAIL_LEAD": me,
        "GODWORLD_PC_MAIL_ME": "artist",
        "GODWORLD_PC_MAIL_OWNER": me,
        "GODWORLD_MAIL_POLL": "0.1",
        **more,
    }


def pc(box: Path, command: str, stdin: str = "") -> subprocess.CompletedProcess:
    """As sshd runs it for the PC's key, whatever the PC asked for."""
    return subprocess.run(
        [SCRIPT, "pc"],
        env=env(box, SSH_ORIGINAL_COMMAND=command),
        input=stdin,
        capture_output=True,
        text=True,
        timeout=20,
    )


def lead(box: Path, *args: str) -> subprocess.CompletedProcess:
    return subprocess.run([SCRIPT, *args], env=env(box), capture_output=True, text=True, timeout=20)


def test_mail_goes_both_ways_and_is_filed(box: Path):
    assert pc(box, "send the house is done, PR #12").returncode == 0
    got = lead(box, "read").stdout
    assert "## artist" in got and "from: artist" in got and "the house is done, PR #12" in got
    assert "no new messages" in lead(box, "read").stdout
    assert lead(box, "send", "artist", "looks great").returncode == 0
    assert "looks great" in pc(box, "read").stdout
    assert "no new messages" in pc(box, "read").stdout


def test_the_other_side_can_open_it(box: Path):
    """Lead and the agent are different Linux users, and the agent isn't in lead's group."""
    lead(box, "send", "artist", "hi")
    for folder in ("in", "in/new", "in/cur", "in/tmp"):
        assert (box / "artist" / folder).stat().st_mode & 0o007 == 0o007
    (mail,) = (box / "artist/in/new").iterdir()
    assert mail.stat().st_mode & 0o004


def test_mail_that_cant_be_opened_isnt_no_mail(box: Path):
    lead(box, "send", "artist", "hi")
    (box / "artist/in/new").chmod(0)
    try:
        done = pc(box, "read")
    finally:
        (box / "artist/in/new").chmod(0o777)
    assert "can't open the mail" in done.stderr
    assert "no new messages" not in done.stdout


def test_a_longer_message_can_be_piped_in(box: Path):
    assert pc(box, "send", "line one\nline two\n").returncode == 0
    assert "line one\nline two" in lead(box, "read").stdout


@pytest.mark.parametrize(
    "command",
    [
        "",
        "bash",
        "ls /",
        "read; id",
        "sendx hi",
        "scp -t /tmp",
        "/usr/lib/openssh/sftp-server",
        "pc",
        "$(id)",
        "../read",
    ],
)
def test_anything_else_is_refused(box: Path, command: str):
    done = pc(box, command)
    assert done.returncode != 0
    assert "only send, tell-graeson, read and watch" in done.stderr
    assert done.stdout == ""


@pytest.mark.parametrize("text", ["$(touch {f})", "`touch {f}`", "x; touch {f}", "x\ntouch {f}", "* ~ $HOME | tee {f}"])
def test_a_message_is_never_run_or_expanded(box: Path, tmp_path: Path, text: str):
    flag = tmp_path / "flag"
    text = text.format(f=flag)
    assert pc(box, f"send {text}").returncode == 0
    assert not flag.exists()
    assert text in lead(box, "read").stdout


def test_control_characters_are_left_out(box: Path):
    pc(box, "send", "red \x1b[31malert\x07\n")
    assert "red [31malert" in lead(box, "read").stdout


def test_empty_and_huge_messages_are_refused(box: Path):
    assert "empty message" in pc(box, "send", "  \n").stderr
    assert "at most 8000 bytes" in pc(box, "send", "x" * 9000).stderr
    assert "no new messages" in lead(box, "read").stdout


def test_a_full_box_is_refused(box: Path):
    new = box / "artist/out/new"
    new.mkdir(parents=True)
    for i in range(100):
        (new / f"{i}.md").write_text("x")
    assert "waiting already" in pc(box, "send one more").stderr


def test_links_and_other_peoples_files_dont_count(box: Path, tmp_path: Path):
    secret = tmp_path / "secret.md"
    secret.write_text("a secret")
    new = box / "artist/out/new"
    new.mkdir(parents=True)
    (new / "link.md").symlink_to(secret)
    assert "a secret" not in lead(box, "read").stdout
    pc(box, "send hello")
    others = subprocess.run(
        [SCRIPT, "read"], env=env(box, GODWORLD_PC_MAIL_OWNER="root"), capture_output=True, text=True, timeout=20
    )
    assert "hello" not in others.stdout


def test_lead_sends_only_to_agents_that_exist(box: Path):
    for name in ("builder", "", "../artist", "artist/out"):
        assert lead(box, "send", name, "hi").returncode != 0


@pytest.mark.parametrize("side", ["pc", "lead"])
def test_watch_names_each_new_message_once(box: Path, side: str):
    args = [SCRIPT, "pc"] if side == "pc" else [SCRIPT, "watch"]
    watching = subprocess.Popen(
        args, env=env(box, SSH_ORIGINAL_COMMAND="watch"), stdout=subprocess.PIPE, text=True, bufsize=1
    )
    try:
        for i in range(2):
            lead(box, "send", "artist", f"hi {i}") if side == "pc" else pc(box, f"send hi {i}")
            assert watching.stdout.readline().startswith("MAIL ")
        time.sleep(0.4)
    finally:
        watching.terminate()
    assert watching.stdout.read() == ""
