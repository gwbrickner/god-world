"""Phone pushes for what matters in the staging world, such as births, weddings and deaths (decision 0040, #294).

Which kinds is in content/happenings/ (`push`).

    uv run --frozen python infra/village_alerts.py

It connects to the world as a client and reads its `history` and `letters` messages. The sim never knows
the ntfy topic: this calls `infra/notify.sh village`, which reads it from outside the repo.

- At most one push per game hour. What happens in the same hour goes into the next one.
- None at night (22:00 to 07:00 in --timezone). What happens then comes in one push at 07:00.
  Only what is as rare as a new age goes out at any hour (`push_at_night`).
- At most one letter a day (#333), from --letters-at on, when he's home: the unread one with the strongest
  reason. One that he reads before that is never pushed.
- No push while --off-file exists. It's read before every push, so there's no restart.
- What was there before it started is never pushed, also after a reconnect.
"""

import argparse
import asyncio
import json
import subprocess
import sys
from collections.abc import Callable
from datetime import date, datetime, time
from pathlib import Path
from zoneinfo import ZoneInfo

import websockets

ROOT = Path(__file__).resolve().parents[1]
CLIENT = "ws://127.0.0.1:8770/v1/client"
HAPPENINGS = ROOT / "content/happenings"
KINDS = {kind["id"] for kind in map(json.loads, (p.read_text() for p in HAPPENINGS.glob("*.json"))) if kind.get("push")}

AT_NIGHT = {p.stem for p in HAPPENINGS.glob("*.json") if json.loads(p.read_text()).get("push_at_night")}
GAME_HOUR = 60  # ticks
MAX_SUMMARY = 200  # notify.sh's limit
RETRY_SECONDS = 10
WEIGHT = {"thanks": 3, "big": 3, "worry": 2, "hurt": 2}  # how strong a reason is, as in sim/letters.gd


class Letters:
    """Which letter goes on his phone, and when. Pure, like Alerts."""

    def __init__(self, timezone: ZoneInfo, at: time = time(17)) -> None:
        self._timezone = timezone
        self._at = at
        self._known: set[str] | None = None  # None until the first message, which has all that are kept
        self._new: dict[str, dict] = {}
        self._pushed_on: date | None = None

    def heard(self, entries: list[dict]) -> None:
        """A `letters` message: all of them after connecting, and then each that's new or has changed."""
        if self._known is None:
            self._known = {letter["id"] for letter in entries}
            return
        for letter in entries:
            if letter["id"] in self._known and letter["id"] not in self._new:
                continue
            self._known.add(letter["id"])
            self._new[letter["id"]] = letter

    def due(self, now: datetime, is_night: bool) -> str | None:
        """The push to send now, if there is one."""
        here = now.astimezone(self._timezone)
        unread = [letter for letter in self._new.values() if not letter["is_read"]]
        if is_night or not unread or self._pushed_on == here.date() or here.time() < self._at:
            return None
        self._pushed_on = here.date()
        self._new = {}  # the others are on the phone's page, and tomorrow has its own
        best = max(unread, key=lambda letter: (WEIGHT[letter["why"]], letter["tick"]))
        return summarize([f"{best['name']} has written to you: {best['text']}"])


class Alerts:
    """Which pushes go out when. Pure, so it's tested without a world or a phone."""

    def __init__(self, timezone: ZoneInfo, night_start: time = time(22), night_end: time = time(7)) -> None:
        self._timezone = timezone
        self._night = (night_start, night_end)
        self._seen: set[tuple] | None = None  # None until the first history message
        self._waiting: list[tuple[str, bool]] = []  # the text, and whether it may go out at night
        self._last_tick: int | None = None

    def heard(self, entries: list[dict], older: bool = False) -> None:
        """A `history` message. The first one, and the `older` parts after it, only say what was there already."""
        keys = [(entry["tick"], entry["kind"], entry["text"]) for entry in entries]
        if self._seen is None or older:
            self._seen = (self._seen or set()) | set(keys)
            return
        for key, entry in zip(keys, entries, strict=True):
            if key not in self._seen and entry["kind"] in KINDS:
                self._waiting.append((entry["text"], entry["kind"] in AT_NIGHT))
            self._seen.add(key)

    def is_night(self, now: datetime) -> bool:
        clock = now.astimezone(self._timezone).time()
        start, end = self._night
        return clock >= start or clock < end if start > end else start <= clock < end

    def due(self, tick: int, now: datetime) -> str | None:
        """The push to send now, if there is one. `tick` is the world's, `now` the real time."""
        night = self.is_night(now)
        ready = [text for text, may_wake in self._waiting if may_wake or not night]
        if not ready:
            return None
        if self._last_tick is not None and 0 <= tick - self._last_tick < GAME_HOUR:
            return None  # a tick that went back is a world loaded from an older save
        self._last_tick = tick
        self._waiting = [one for one in self._waiting if one[0] not in ready]
        return summarize(ready)

    def drop(self) -> None:
        """Forgets what's waiting, while alerts are off."""
        self._waiting = []


def summarize(texts: list[str]) -> str:
    """For example "Pip Holt was born to Mira and Tom, and 2 more"."""
    more = len(texts) - 1
    tail = "" if more == 0 else f", and {more} more"
    first = " ".join(texts[0].split())
    if len(first) + len(tail) > MAX_SUMMARY:
        first = first[: MAX_SUMMARY - len(tail) - 1].rstrip() + "…"
    return first + tail


def send(summary: str, notify: Path) -> None:
    result = subprocess.run([str(notify), "village", summary, "-"], capture_output=True, text=True)
    if result.returncode != 0:
        print(f"village-alerts: push not sent: {result.stderr.strip()}", file=sys.stderr, flush=True)


async def watch(args: argparse.Namespace, alerts: Alerts, letters: Letters, clock: Callable[[], datetime]) -> None:
    """One connection, until the world goes away."""
    async with websockets.connect(args.client, max_size=None) as ws:
        hello = {"client_version": "village-alerts", "kind": args.kind}
        await ws.send(json.dumps({"v": 1, "type": "hello", "id": "alerts-1", "tick": 0, "body": hello}))
        async for raw in ws:
            message = json.loads(raw)
            if message["type"] == "history":
                alerts.heard(message["body"]["entries"], message["body"].get("older", False))
            elif message["type"] == "letters":
                letters.heard(message["body"]["entries"])
            elif message["type"] == "snapshot":
                if args.off_file.exists():
                    alerts.drop()
                    continue
                letter = letters.due(clock(), alerts.is_night(clock()))
                if letter is not None:
                    send(letter, args.notify)
                summary = alerts.due(message["tick"], clock())
                if summary is not None:
                    send(summary, args.notify)


async def run(args: argparse.Namespace, clock: Callable[[], datetime] = lambda: datetime.now().astimezone()) -> None:
    alerts = Alerts(ZoneInfo(args.timezone), time.fromisoformat(args.night_start), time.fromisoformat(args.night_end))
    letters = Letters(ZoneInfo(args.timezone), time.fromisoformat(args.letters_at))
    while True:
        try:
            await watch(args, alerts, letters, clock)
        except (OSError, websockets.WebSocketException) as e:
            print(f"village-alerts: lost the world: {e!r}", file=sys.stderr, flush=True)
        await asyncio.sleep(args.retry_seconds)


def parser() -> argparse.ArgumentParser:
    out = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    out.add_argument("--client", default=CLIENT, help="the world's client address")
    out.add_argument("--kind", default="watcher", help="what it says it is in its hello")
    out.add_argument("--notify", type=Path, default=ROOT / "infra/notify.sh")
    out.add_argument("--off-file", type=Path, default=Path("/srv/godworld/village-alerts-off"))
    out.add_argument("--timezone", default="America/New_York", help="Graeson's, for the night")
    out.add_argument("--night-start", default="22:00")
    out.add_argument("--night-end", default="07:00")
    out.add_argument("--letters-at", default="17:00", help="from when on a letter may come, his time")
    out.add_argument("--retry-seconds", type=float, default=RETRY_SECONDS)
    return out


if __name__ == "__main__":
    asyncio.run(run(parser().parse_args()))
