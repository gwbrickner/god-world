#!/usr/bin/env python3
"""The mail between the agents on one screen, for Graeson, and a line to write to any of them.

    ssh -t <dev VM> village-mail

It shows lead's and builder's mailbox (agent-msg.sh) and the mail with agents on the PC
(pc-mail.sh), oldest first, and looks for new mail every second. It never files or changes
anything it shows. What he writes is a file of his own Linux user, which is how the agents
know it's from him. Only the standard library, so it runs from /usr/local/bin.
"""

import argparse
import curses
import os
import re
import textwrap
from dataclasses import dataclass
from datetime import UTC, datetime
from pathlib import Path
from zoneinfo import ZoneInfo

AGENTS = ("lead", "builder")
ME = "graeson"
ALL = "everyone"
SHORT_LINES = 8
KEEP = 300
REFRESH_MS = 1000
HELP = "Tab: who to   F4: everyone   Enter: send   PgUp/PgDn: scroll   F2: long mail   F3: filter   Esc: quit"
CONTROL = re.compile(r"[\x00-\x08\x0b-\x1f\x7f-\x9f]")
NAME = re.compile(r"^(\d{8}T\d{6})Z-([a-z]+)-")


@dataclass(frozen=True)
class Mail:
    when: datetime
    sender: str
    to: str
    text: str
    name: str


@dataclass(frozen=True)
class Boxes:
    agents: Path  # lead's and builder's
    pc: Path  # with agents on the PC

    def pc_agents(self) -> list[str]:
        try:
            return sorted(p.name for p in self.pc.iterdir() if p.is_dir())
        except OSError:
            return []

    def recipients(self) -> list[str]:
        return [*AGENTS, *self.pc_agents()]

    def folders(self) -> list[tuple[Path, str]]:
        """Every folder with mail in it, and who it's to."""
        found = [(self.agents / name, name) for name in (*AGENTS, ME)]
        for name in self.pc_agents():
            found += [(self.pc / name / "in", name), (self.pc / name / "out", "lead")]
            found.append((self.pc / name / "graeson", ME))
        return [(box / state, to) for box, to in found for state in ("new", "cur")]


def load(boxes: Boxes, keep: int = KEEP) -> list[Mail]:
    """The newest mail, oldest first. Whatever can't be read is left out."""
    files = {}
    for folder, to in boxes.folders():
        try:
            for path in folder.iterdir():
                if NAME.match(path.name) and path.suffix == ".md":
                    files[path.name] = (path, to)
        except OSError:
            continue
    mails = []
    for name in sorted(files)[-keep:]:
        path, to = files[name]
        try:
            raw = path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue  # filed this very moment: the next look finds it
        _, _, body = raw.partition("\n\n")
        when, sender = NAME.match(name).groups()
        sent = datetime.strptime(when, "%Y%m%dT%H%M%S").replace(tzinfo=UTC)
        mails.append(Mail(sent, sender, to, CONTROL.sub("", body).strip(), name))
    return mails


def state_of(boxes: Boxes) -> list[tuple[str, int]]:
    """Differs once any mail came, went or moved: a folder's time changes with its files."""
    seen = []
    for folder, _ in boxes.folders():
        try:
            seen.append((str(folder), folder.stat().st_mtime_ns))
        except OSError:
            continue
    return seen


def send(boxes: Boxes, to: str, text: str) -> None:
    if to not in boxes.recipients():
        raise ValueError(f"nobody called {to}")
    if not text.strip():
        raise ValueError("empty message")
    box = boxes.agents / to if to in AGENTS else boxes.pc / to / "in"
    for state in ("new", "cur", "tmp"):
        (box / state).mkdir(parents=True, exist_ok=True)
    now = datetime.now(UTC)
    name = f"{now:%Y%m%dT%H%M%SZ}-{ME}-{os.getpid()}{now.microsecond:06d}.md"
    # Written in tmp/ and moved, so nobody sees half a message.
    part = box / "tmp" / name
    part.write_text(f"from: {ME}\nto: {to}\nsent: {now:%Y-%m-%dT%H:%M:%SZ}\n\n{text.strip()}\n", encoding="utf-8")
    part.chmod(0o664)  # an agent on the PC isn't in the group; the folder keeps everyone else out
    part.rename(box / "new" / name)


def send_all(boxes: Boxes, text: str) -> list[str]:
    """To every agent. Returns who got it: one box that fails doesn't stop the others."""
    if not text.strip():
        raise ValueError("empty message")
    got, failed = [], []
    for name in boxes.recipients():
        try:
            send(boxes, name, text)
            got.append(name)
        except OSError:
            failed.append(name)
    if failed:
        raise OSError(f"{', '.join(failed)} didn't get it, {', '.join(got) or 'nobody'} did")
    return got


def lines(mails: list[Mail], width: int, zone: ZoneInfo, in_full: bool) -> list[tuple[str, str]]:
    """What to draw, as (who it's from, text). An empty `who` is the message itself."""
    out = []
    for mail in mails:
        to = "YOU" if mail.to == ME else mail.to
        out.append((mail.sender, f"{mail.when.astimezone(zone):%a %H:%M}  {mail.sender} → {to}"))
        body = []
        for line in mail.text.split("\n"):
            body += textwrap.wrap(line, max(width - 2, 10), subsequent_indent="  " if line[:2] == "- " else "") or [""]
        more = len(body) - SHORT_LINES
        if more > 1 and not in_full:
            body = [*body[:SHORT_LINES], f"... {more} more lines (F2)"]
        out += [("", f"  {line}") for line in body]
        out.append(("", ""))
    return out


class Screen:
    def __init__(self, window: "curses.window", boxes: Boxes, zone: ZoneInfo) -> None:
        self.window, self.boxes, self.zone = window, boxes, zone
        self.mails: list[Mail] = []
        self.seen: list[tuple[str, int]] | None = None
        self.to = "lead"
        self.only = ""
        self.typed = ""
        self.note = ""
        self.up = 0  # lines scrolled back from the newest
        self.in_full = False
        curses.curs_set(1)
        curses.use_default_colors()
        self.colors = {}
        for i, (who, color) in enumerate(
            {"lead": curses.COLOR_YELLOW, "builder": curses.COLOR_CYAN, ME: curses.COLOR_GREEN}.items(), 1
        ):
            curses.init_pair(i, color, -1)
            self.colors[who] = curses.color_pair(i) | curses.A_BOLD
        curses.init_pair(9, curses.COLOR_MAGENTA, -1)
        window.timeout(REFRESH_MS)

    def run(self) -> None:
        """Reads and draws only when there's something new: it may stay open for days, next to
        a model that waits for every busy core."""
        self.look()
        self.draw()
        while True:
            try:
                key = self.window.get_wch()
            except curses.error:  # nobody typed for a while
                if self.look():
                    self.draw()
                continue
            if not self.press(key):
                return
            self.look()
            self.draw()

    def look(self) -> bool:
        """Loads the mail if any folder changed. Returns whether it did."""
        seen = state_of(self.boxes)
        if seen == self.seen:
            return False
        mails = load(self.boxes)
        if self.mails and mails and mails[-1].name != self.mails[-1].name:
            curses.beep()
        self.mails, self.seen = mails, seen
        return True

    def press(self, key: str | int) -> bool:
        """Returns False to quit."""
        page = max(self.window.getmaxyx()[0] - 6, 1)
        if key in ("\x1b", "\x03"):
            return False
        if key in ("\n", "\r", curses.KEY_ENTER):
            self.send()
        elif key == "\t":
            names = [*self.boxes.recipients(), ALL]
            self.to = names[(names.index(self.to) + 1) % len(names)] if self.to in names else names[0]
        elif key == curses.KEY_F4:
            self.to = "lead" if self.to == ALL else ALL
        elif key in ("\x7f", "\b", curses.KEY_BACKSPACE):
            self.typed = self.typed[:-1]
        elif key == "\x15":  # Ctrl+U
            self.typed = ""
        elif key in (curses.KEY_PPAGE, curses.KEY_UP):
            self.up += page if key == curses.KEY_PPAGE else 1
        elif key in (curses.KEY_NPAGE, curses.KEY_DOWN):
            self.up = max(self.up - (page if key == curses.KEY_NPAGE else 1), 0)
        elif key == curses.KEY_F2:
            self.in_full = not self.in_full
        elif key == curses.KEY_F3:
            names = ["", ME, *self.boxes.recipients()]
            self.only = names[(names.index(self.only) + 1) % len(names)] if self.only in names else ""
        elif isinstance(key, str) and key.isprintable():
            self.typed += key
            self.note = ""
        return True

    def send(self) -> None:
        if not self.typed.strip():
            return
        try:
            if self.to == ALL:
                got = ", ".join(send_all(self.boxes, self.typed))
            else:
                send(self.boxes, self.to, self.typed)
                got = self.to
            self.typed, self.note, self.up = "", f"sent to {got}", 0
        except (OSError, ValueError) as error:
            self.note = f"not sent: {error}"

    def draw(self) -> None:
        height, width = self.window.getmaxyx()
        self.window.erase()
        shown = [m for m in self.mails if self.only in ("", m.sender, m.to)]
        title = f" god-world mail   {len(shown)} messages" + (f", only {self.only}" if self.only else "")
        self.put(0, title.ljust(width), curses.A_REVERSE)
        room = max(height - 5, 1)
        rows = lines(shown, width - 1, self.zone, self.in_full)
        self.up = min(self.up, max(len(rows) - room, 0))
        end = len(rows) - self.up
        for y, (who, text) in enumerate(rows[max(end - room, 0) : end], 1):
            self.put(y, text, self.colors.get(who, curses.color_pair(9) | curses.A_BOLD) if who else 0)
        self.put(height - 4, "─" * (width - 1), curses.A_DIM)
        self.put(height - 2, self.note or (f"{self.up} lines back" if self.up else ""), curses.A_DIM)
        self.put(height - 1, HELP, curses.A_DIM)
        prompt = f"to {self.to}> "
        self.put(height - 3, prompt + self.typed[-max(width - len(prompt) - 2, 1) :], curses.A_BOLD)
        self.window.refresh()

    def put(self, y: int, text: str, style: int) -> None:
        height, width = self.window.getmaxyx()
        if 0 <= y < height:
            try:
                self.window.addnstr(y, 0, text, width - 1, style)
            except curses.error:
                pass  # the window just got smaller


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--agents", type=Path, default=Path("/srv/godworld/mailbox"))
    parser.add_argument("--pc", type=Path, default=Path("/srv/pc-mail"))
    parser.add_argument("--zone", default="America/New_York")
    parser.add_argument("--print", action="store_true", help="print the newest mail and leave")
    args = parser.parse_args()
    boxes, zone = Boxes(args.agents, args.pc), ZoneInfo(args.zone)
    if not os.access(args.agents, os.R_OK | os.X_OK):
        raise SystemExit("village-mail: you can't read the mailbox yet. Log out and in again after the setup.")
    os.umask(0o007)
    if args.print:
        print("\n".join(text for _, text in lines(load(boxes, 10), 100, zone, False)))
        return
    os.environ.setdefault("ESCDELAY", "25")
    os.nice(10)
    curses.wrapper(lambda window: Screen(window, boxes, zone).run())


if __name__ == "__main__":
    main()
