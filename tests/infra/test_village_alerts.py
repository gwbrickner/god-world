"""infra/village_alerts.py: when pushes go out, with a fake clock, a fake world and a fake notify.sh."""

import asyncio
import importlib.util
import json
from datetime import datetime, time
from pathlib import Path
from zoneinfo import ZoneInfo

import websockets

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("village_alerts", ROOT / "infra/village_alerts.py")
alerts_module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(alerts_module)
Alerts, Letters, summarize = alerts_module.Alerts, alerts_module.Letters, alerts_module.summarize

NEW_YORK = ZoneInfo("America/New_York")
NOON = datetime(2026, 12, 21, 12, 0, tzinfo=NEW_YORK)


def entry(tick: int, text: str, kind: str = "birth") -> dict:
    return {"tick": tick, "date": "spring day 1, year 1", "kind": kind, "text": text, "villager_ids": []}


def started(*old: dict) -> Alerts:
    alerts = Alerts(NEW_YORK)
    alerts.heard(list(old))
    return alerts


def test_what_was_there_already_is_never_pushed():
    old = entry(5, "Ana and Tom got married", "wedding")
    alerts = started(old)
    assert alerts.due(100, NOON) is None
    alerts.heard([old])  # after a reconnect the sim sends everything again
    assert alerts.due(100, NOON) is None
    alerts.heard([old, entry(90, "Pip Holt was born")])
    assert alerts.due(100, NOON) == "Pip Holt was born"


def test_only_births_weddings_and_deaths():
    alerts = started()
    alerts.heard([entry(1, "The first storehouse was finished", "first"), entry(2, "The god made a boat", "made")])
    assert alerts.due(10, NOON) is None
    alerts.heard([entry(3, "Hanne Fenn died of old age at 74", "death")])
    assert alerts.due(10, NOON) == "Hanne Fenn died of old age at 74"


def test_at_most_one_an_hour_and_the_rest_come_together():
    alerts = started()
    alerts.heard([entry(10, "Pip Holt was born")])
    assert alerts.due(10, NOON) == "Pip Holt was born"
    alerts.heard([entry(20, "Ana and Tom got married", "wedding"), entry(30, "Bram Fenn was born")])
    assert alerts.due(69, NOON) is None, "not yet a game hour"
    assert alerts.due(70, NOON) == "Ana and Tom got married, and 1 more"
    assert alerts.due(200, NOON) is None, "nothing new"


def test_a_new_age_wakes_him_and_nothing_else_does():
    night = NOON.replace(hour=3)
    alerts = started()
    alerts.heard([entry(10, "Pip Holt was born"), entry(11, "The village entered a new age: the Renaissance", "era")])
    assert alerts.due(100, night) == "The village entered a new age: the Renaissance"
    assert alerts.due(300, night) is None
    assert alerts.due(400, NOON) == "Pip Holt was born"


def test_none_at_night_and_one_in_the_morning():
    alerts = started()
    alerts.heard([entry(10, "Pip Holt was born"), entry(20, "Bram Fenn was born")])
    for hour, minute in ((22, 0), (23, 59), (3, 0), (6, 59)):
        assert alerts.due(1000 * hour + minute, NOON.replace(hour=hour, minute=minute)) is None
    assert alerts.due(9000, NOON.replace(hour=7)) == "Pip Holt was born, and 1 more"


def test_the_night_is_in_graesons_time():
    alerts = Alerts(NEW_YORK)
    assert alerts.is_night(datetime(2026, 12, 22, 4, 0, tzinfo=ZoneInfo("UTC"))), "23:00 in New York"
    assert not alerts.is_night(datetime(2026, 12, 22, 13, 0, tzinfo=ZoneInfo("UTC")))
    day_shift = Alerts(NEW_YORK, time(9), time(17))
    assert day_shift.is_night(NOON) and not day_shift.is_night(NOON.replace(hour=8))


def test_a_world_from_an_older_save_starts_the_hour_over():
    alerts = started()
    alerts.heard([entry(500, "Pip Holt was born")])
    assert alerts.due(500, NOON) is not None
    alerts.heard([entry(400, "Bram Fenn was born")])
    assert alerts.due(450, NOON) == "Bram Fenn was born"


def test_a_summary_fits_a_push():
    assert summarize(["a"]) == "a"
    long = summarize(["word " * 80, "b", "c"])
    assert len(long) <= 200 and long.endswith("…, and 2 more")


def letter(number: int, why: str = "thanks", is_read: bool = False) -> dict:
    who = {"id": f"letter-{number}", "villager_id": "tom", "name": "Tom Holt", "tick": number, "why": why}
    return who | {"text": f"Words {number}.", "is_read": is_read}


FIVE = datetime(2026, 12, 21, 17, 0, tzinfo=NEW_YORK)


def test_one_letter_a_day_once_he_is_home_and_the_strongest():
    letters = Letters(NEW_YORK)
    letters.heard([letter(1)])
    assert letters.due(FIVE, False) is None, "it was there already"
    for number, why in enumerate(["thanks", "big", "worry"], start=2):
        letters.heard([letter(number, why)])
    assert letters.due(NOON, False) is None, "he's at work"
    assert letters.due(FIVE, True) is None, "never at night"
    assert letters.due(FIVE, False) == "Tom Holt has written to you: Words 3.", "the newest of the strongest"
    letters.heard([letter(5, "hurt")])
    assert letters.due(FIVE.replace(hour=20), False) is None, "one a day"
    assert letters.due(FIVE.replace(day=22, hour=9), False) is None
    assert letters.due(FIVE.replace(day=22), False) == "Tom Holt has written to you: Words 5."


def test_reasons_weigh_as_much_as_in_the_village():
    line = next(line for line in (ROOT / "sim/letters.gd").read_text().splitlines() if line.startswith("const WEIGHT"))
    for why, weight in alerts_module.WEIGHT.items():
        assert f"{why.upper()}: {weight}" in line


def test_a_letter_he_has_read_is_not_pushed():
    letters = Letters(NEW_YORK)
    letters.heard([])
    letters.heard([letter(1, "worry")])
    letters.heard([letter(2)])
    letters.heard([letter(1, "worry", is_read=True)])
    assert letters.due(FIVE, False) == "Tom Holt has written to you: Words 2."
    letters.heard([letter(1, is_read=True), letter(2)])  # after a reconnect
    assert letters.due(FIVE.replace(day=22), False) is None


def test_against_a_world(tmp_path):
    """A fake world sends history and snapshots; a fake notify.sh writes down what it got."""
    sent = tmp_path / "sent.txt"
    notify = tmp_path / "notify.sh"
    notify.write_text(f'#!/bin/sh\nprintf "%s|%s|%s\\n" "$1" "$2" "$3" >> {sent}\n')
    notify.chmod(0o755)
    off = tmp_path / "off"
    hellos = []

    async def world(ws) -> None:
        def message(kind: str, body: dict, tick: int) -> str:
            return json.dumps({"v": 1, "type": kind, "id": "sim-1", "tick": tick, "body": body})

        hellos.append(json.loads(await ws.recv())["body"])
        await ws.send(message("history", {"entries": [entry(1, "Ana and Tom got married", "wedding")]}, 5))
        await ws.send(message("snapshot", {}, 5))
        await ws.send(message("history", {"entries": [entry(6, "Pip Holt was born")]}, 6))
        await ws.send(message("snapshot", {}, 6))
        while not sent.exists():  # the watcher reads at its own pace
            await asyncio.sleep(0.01)
        off.touch()
        await ws.send(message("history", {"entries": [entry(200, "Bram Fenn was born")]}, 200))
        await ws.send(message("snapshot", {}, 200))
        await ws.close()

    async def scenario() -> None:
        async with websockets.serve(world, "127.0.0.1", 0) as server:
            args = alerts_module.parser().parse_args(
                ["--client", f"ws://127.0.0.1:{server.sockets[0].getsockname()[1]}", "--notify", str(notify)]
            )
            args.off_file = off
            await alerts_module.watch(args, Alerts(NEW_YORK), Letters(NEW_YORK), lambda: NOON)

    asyncio.run(asyncio.wait_for(scenario(), 10))
    assert sent.read_text().splitlines() == ["village|Pip Holt was born|-"], "the old one isn't, and off is off"
    assert hellos == [{"client_version": "village-alerts", "kind": "watcher"}]
