"""infra/village_mail.py: Graeson's screen for the agents' mail."""

import curses
import getpass
import subprocess
import sys
from pathlib import Path
from zoneinfo import ZoneInfo

import pytest

INFRA = Path(__file__).resolve().parents[2] / "infra"
sys.path.insert(0, str(INFRA))

import village_mail  # noqa: E402

EST = ZoneInfo("America/New_York")


@pytest.fixture
def boxes(tmp_path: Path) -> village_mail.Boxes:
    for name in ("lead", "builder"):
        (tmp_path / "mailbox" / name / "new").mkdir(parents=True)
    (tmp_path / "pc/artist").mkdir(parents=True)
    return village_mail.Boxes(tmp_path / "mailbox", tmp_path / "pc")


def put(folder: Path, stamp: str, sender: str, text: str) -> Path:
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / f"{stamp}Z-{sender}-1.md"
    path.write_text(f"from: {sender}\nsent: x\n\n{text}\n", encoding="utf-8")
    return path


def test_all_conversations_come_together_oldest_first(boxes):
    put(boxes.pc / "artist/out/new", "20261222T030620", "artist", "hello")
    put(boxes.agents / "lead/cur", "20261222T030100", "builder", "done\n\nsecond paragraph")
    put(boxes.agents / "builder/new", "20261222T030200", "lead", "nice")
    put(boxes.pc / "artist/in/cur", "20261222T030700", "lead", "welcome")
    mails = village_mail.load(boxes)
    assert [(m.sender, m.to) for m in mails] == [
        ("builder", "lead"),
        ("lead", "builder"),
        ("artist", "lead"),
        ("lead", "artist"),
    ]
    assert mails[0].text == "done\n\nsecond paragraph"


def test_it_shows_local_time_and_shortens_long_mail(boxes):
    put(boxes.agents / "lead/new", "20261222T030100", "builder", "\n".join(f"line {i}" for i in range(20)))
    mails = village_mail.load(boxes)
    short = [text for _, text in village_mail.lines(mails, 80, EST, False)]
    assert short[0] == "Mon 22:01  builder → lead"
    assert short[-2] == "  ... 12 more lines (F2)"
    assert len(village_mail.lines(mails, 80, EST, True)) == 22


def test_nothing_drawn_is_wider_than_the_window(boxes):
    put(boxes.agents / "lead/new", "20261222T030100", "builder", "word " * 60 + "x" * 200)
    rows = village_mail.lines(village_mail.load(boxes), 40, EST, True)
    assert max(len(text) for _, text in rows) <= 40


def test_control_characters_are_left_out(boxes):
    put(boxes.agents / "lead/new", "20261222T030100", "builder", "red \x1b[31malert\x07 \x9b2J")
    assert village_mail.load(boxes)[0].text == "red [31malert 2J"


def test_unreadable_folders_and_other_files_are_skipped(boxes):
    (boxes.agents / "lead/new/notes.txt").write_text("x")
    (boxes.agents / "builder/new").chmod(0)
    put(boxes.agents / "lead/new", "20261222T030100", "builder", "hi")
    try:
        assert [m.text for m in village_mail.load(boxes)] == ["hi"]
    finally:
        (boxes.agents / "builder/new").chmod(0o755)


def test_what_he_writes_reaches_each_agent_through_their_own_script(boxes, tmp_path):
    me = getpass.getuser()
    common = {"PATH": "/usr/bin:/bin", "GODWORLD_OWNER_FILE": str(tmp_path / "none")}
    village_mail.send(boxes, "builder", "well done; $(id)")
    got = subprocess.run(
        [INFRA / "agent-msg.sh", "read"],
        env=common | {"GODWORLD_MAILBOX": str(boxes.agents), "GODWORLD_AGENT": "builder", "GODWORLD_MAIL_OWNERS": me},
        capture_output=True,
        text=True,
    ).stdout
    assert "from: graeson" in got and "well done; $(id)" in got
    village_mail.send(boxes, "artist", "warmer light")
    pc = {
        "GODWORLD_PC_MAIL": str(boxes.pc),
        "GODWORLD_PC_MAIL_ME": "artist",
        "GODWORLD_PC_MAIL_LEAD": me,
        "SSH_ORIGINAL_COMMAND": "read",
    }
    got = subprocess.run([INFRA / "pc-mail.sh", "pc"], env=common | pc, capture_output=True, text=True).stdout
    assert "from: graeson" in got and "warmer light" in got
    assert [m.sender for m in village_mail.load(boxes)] == ["graeson", "graeson"]


def test_he_can_only_write_to_agents_and_not_nothing(boxes):
    for to, text in (("nobody", "hi"), ("../lead", "hi"), ("lead", "  ")):
        with pytest.raises(ValueError):
            village_mail.send(boxes, to, text)


def test_an_agent_can_write_to_him(boxes):
    done = subprocess.run(
        [INFRA / "agent-msg.sh", "send", "graeson", "the week is done"],
        env={"PATH": "/usr/bin:/bin", "GODWORLD_MAILBOX": str(boxes.agents), "GODWORLD_AGENT": "builder"},
        capture_output=True,
        text=True,
    )
    assert done.returncode == 0, done.stderr
    assert [(m.sender, m.to) for m in village_mail.load(boxes)] == [("builder", "graeson")]


def test_an_owner_file_that_root_doesnt_own_counts_for_nothing(boxes, tmp_path):
    owner = tmp_path / "owner"
    owner.write_text(getpass.getuser() + "\n")
    village_mail.send(boxes, "builder", "hi")
    got = subprocess.run(
        [INFRA / "agent-msg.sh", "read"],
        env={
            "PATH": "/usr/bin:/bin",
            "GODWORLD_MAILBOX": str(boxes.agents),
            "GODWORLD_AGENT": "builder",
            "GODWORLD_MAIL_OWNERS": "lead_only",
            "GODWORLD_OWNER_FILE": str(owner),
        },
        capture_output=True,
        text=True,
    )
    assert "hi" not in got.stdout.split("agent-msg")[0]


def test_he_can_write_to_everyone_at_once(boxes):
    assert village_mail.send_all(boxes, "good night all") == ["lead", "builder", "artist"]
    assert [(m.sender, m.to) for m in village_mail.load(boxes)].count(("graeson", "builder")) == 1
    assert len(village_mail.load(boxes)) == 3
    with pytest.raises(ValueError):
        village_mail.send_all(boxes, " ")


def test_everyone_hears_who_didnt_get_it(boxes):
    (boxes.agents / "builder/new").rmdir()
    (boxes.agents / "builder").chmod(0o500)
    try:
        with pytest.raises(OSError, match="builder didn't get it, lead, artist did"):
            village_mail.send_all(boxes, "hi")
    finally:
        (boxes.agents / "builder").chmod(0o755)


def test_the_artist_can_answer_him(boxes, tmp_path):
    env = {
        "PATH": "/usr/bin:/bin",
        "GODWORLD_PC_MAIL": str(boxes.pc),
        "GODWORLD_PC_MAIL_ME": "artist",
        "GODWORLD_OWNER_FILE": str(tmp_path / "none"),
        "SSH_ORIGINAL_COMMAND": "tell-graeson the roof is done",
    }
    assert subprocess.run([INFRA / "pc-mail.sh", "pc"], env=env, capture_output=True).returncode == 0
    mails = village_mail.load(boxes)
    assert [(m.sender, m.to, m.text) for m in mails] == [("artist", "graeson", "the roof is done")]
    assert village_mail.lines(mails, 80, EST, False)[0][1].endswith("artist → YOU")


class Window:
    """Gives these keys, one per turn. None is a turn in which nobody types."""

    def __init__(self, keys):
        self.keys = list(keys)

    def get_wch(self):
        key = self.keys.pop(0)
        if callable(key):
            key = key()
        if key is None:
            raise curses.error("no input")
        return key

    def getmaxyx(self):
        return (30, 100)


def screen(boxes, keys, monkeypatch):
    """A Screen without a terminal, that counts how often it loads and draws."""
    it = village_mail.Screen.__new__(village_mail.Screen)
    it.window, it.boxes, it.zone = Window(keys), boxes, EST
    it.mails, it.seen, it.to, it.only, it.typed, it.note, it.up, it.in_full = [], None, "lead", "", "", "", 0, False
    count = {"load": 0, "draw": 0, "beep": 0}
    load = village_mail.load

    def counted(kind, then=lambda *_: None):
        def run(*args):
            count[kind] += 1
            return then(*args)

        return run

    monkeypatch.setattr(village_mail, "load", counted("load", load))
    monkeypatch.setattr(curses, "beep", counted("beep"))
    it.draw = counted("draw")
    return it, count


def test_an_open_screen_does_nothing_while_nothing_happens(boxes, monkeypatch):
    put(boxes.agents / "lead/new", "20261222T030100", "builder", "hi")
    it, count = screen(boxes, [None] * 50 + ["\x1b"], monkeypatch)
    it.run()
    assert count == {"load": 1, "draw": 1, "beep": 0}


def test_new_mail_shows_up_and_beeps(boxes, monkeypatch):
    put(boxes.agents / "lead/new", "20261222T030100", "builder", "hi")

    def mail_comes():
        put(boxes.pc / "artist/out/new", "20261222T030620", "artist", "done")

    it, count = screen(boxes, [None, mail_comes, None, "\x1b"], monkeypatch)
    it.run()
    assert [m.text for m in it.mails] == ["hi", "done"]
    assert count == {"load": 2, "draw": 2, "beep": 1}


def test_typing_is_drawn_at_once(boxes, monkeypatch):
    it, count = screen(boxes, ["o", "k", "\x1b"], monkeypatch)
    it.run()
    assert it.typed == "ok" and count["draw"] == 3 and count["load"] == 1
