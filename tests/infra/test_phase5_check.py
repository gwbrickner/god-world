"""infra/phase5_check.py's bookkeeping, on made-up snapshots (the check itself needs staging)."""

import importlib.util
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("phase5_check", ROOT / "infra/phase5_check.py")
phase5 = importlib.util.module_from_spec(spec)
spec.loader.exec_module(phase5)


def snap(minute: int, day: int = 1, food: int = 50, activity: str = "gathering wood at the forest", **extra) -> dict:
    return {
        "time_text": f"spring day {day}, year 1, {minute // 60:02d}:{minute % 60:02d}",
        "villagers": [
            {"id": "tom", "activity": activity, "job": "woodcutter"},
            {"id": "elsie", "activity": "playing"},
        ],
        "stores": {"food_store": {"food": food, "wood": 10}},
        **extra,
    }


def run_day(tracker, day: int = 1, activity: str = "gathering wood at the forest", food=lambda m: 50, **extra):
    for minute in range(0, 1440, 10):
        tracker.snapshot((day - 1) * 1440 + minute, snap(minute, day, food(minute), activity, **extra))


def result(tracker, start: str) -> tuple[bool, str]:
    return next((ok, numbers) for what, ok, numbers in tracker.results() if what.startswith(start))


def test_a_full_work_day_counts_only_work_hours_without_the_meal():
    t = phase5.Tracker()
    run_day(t)
    assert t.worked["spring day 1"]["tom"] == 7 * 60  # 08:00-16:00 less the meal hour
    assert "elsie" not in t.workers["spring day 1"]  # no job: a child
    assert result(t, "Everyone works")[0]


def test_someone_who_idles_all_day_is_short():
    t = phase5.Tracker()
    run_day(t, activity="wandering")
    ok, numbers = result(t, "Everyone works")
    assert not ok
    assert "tom 0.0 h" in numbers


def test_part_days_are_not_judged():
    t = phase5.Tracker()
    for minute in range(600, 1440, 10):  # starts at 10:00
        t.snapshot(minute, snap(minute, activity="wandering"))
    ok, numbers = result(t, "Everyone works")
    assert not ok
    assert numbers.startswith("0 days")


def test_stock_that_rises_and_falls_passes_and_negative_fails():
    t = phase5.Tracker()
    run_day(t, food=lambda m: 40 + (m // 100) % 3)
    assert result(t, "Stock rises")[0]
    t.snapshot(2000, snap(100, day=2, food=-1))
    ok, numbers = result(t, "Stock rises")
    assert not ok
    assert "food -1" in numbers


def test_low_food_and_foraging():
    t = phase5.Tracker()
    run_day(t, activity="gathering at the berry bushes", food=lambda m: 3 if m > 700 else 50)
    ok, numbers = result(t, "Food runs low")
    assert ok
    assert "low at spring day 1, year 1, 11:50" in numbers
    assert "tom" in numbers


def test_no_stores_yet_is_not_low_food():
    t = phase5.Tracker()
    body = snap(600)
    del body["stores"]
    t.snapshot(600, body)
    assert not result(t, "Food runs low")[0]


def test_regrowth_buildings_and_proposals():
    t = phase5.Tracker()
    t.snapshot(0, snap(0, resources={"berry_bushes": 10}))
    t.snapshot(10, snap(10, resources={"berry_bushes": 22}))
    assert result(t, "Regrowth")[0]
    assert not result(t, "An ordered building")[0]
    t.world_static({"places": [{"id": "well"}, {"id": "storehouse_1", "building": "storehouse"}]})
    assert result(t, "An ordered building")[0]
    proposal = {"id": "p1", "name": "Mira Holt", "label": "drying rack", "reason": "Berries rot"}
    t.snapshot(20, snap(20, proposals=[proposal]))
    ok, numbers = result(t, "A villager proposal")
    assert ok
    assert "Mira Holt: drying rack" in numbers
