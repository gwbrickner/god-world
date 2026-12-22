"""infra/phase75_check.py, on made-up runs. The check itself takes hours."""

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "infra"))

import phase75_check as check  # noqa: E402


def log(people=(15, 17), seed="ada", years=10, **more) -> str:
    data = {
        "seed": seed,
        "years": years,
        "changes": {},
        "people": list(people),
        "deaths": {"old_age": 4},
        "lowest_food": [6.1, 3.2],
        "happened": {"storm": 30, "wedding": 2},
        "wealth": [1.5, 2.1],
        "born_into_debt": 0,
        "animals": 9,
        "ms_per_tick": 0.41,
    }
    return f"some line\nRESULT {{}} {seed}\nDATA {json.dumps(data | more)}\n"


def test_a_good_run_passes_and_is_in_the_report():
    runs = [check.read_run("one", log())]
    found = check.problems(runs, [15], ["ada"], 10)
    text = check.report(runs, found)
    assert found == []
    assert "| 15 | ada | 10 | 17 | 4 old_age | 6.1, 3.2 | 9 | 0.41 | nothing |" in text
    assert "- 15 ada: 1.5, 2.1; 0" in text
    assert "| storms | 30 |" in text
    assert "**All parts passed.**" in text


def test_a_feature_nobody_saw_is_pointed_out():
    runs = [check.read_run("one", log())]
    warning = next(line for line in check.report(runs, []).splitlines() if "Never seen" in line)
    assert "geese" in warning and "debts" in warning
    assert "storms" not in warning
    assert "births" not in warning, "these runs can't have any"


def test_a_run_with_something_switched_off_is_not_a_full_one():
    changes = {"accidents": {"on": False}, "births": {"max_villagers": 30}}
    runs = [check.read_run("one", log(changes=changes))]
    found = check.problems(runs, [15], ["ada"], 10)
    assert found == ["no full run of 10 years with 15 people and seed ada"]
    assert '"accidents": {"on": false}' in check.report(runs, found)
    grown = [check.read_run("one", log(changes={"births": {"max_villagers": 30}}))]
    assert check.problems(grown, [15], ["ada"], 10) == []


def test_a_village_that_died_out_fails():
    found = check.problems([check.read_run("one", log(people=(15, 0)))], [15], ["ada"], 10)
    assert found == ["one: the village died out"]
    assert "**Some parts failed.**" in check.report([], found)


def test_a_run_that_stopped_is_short_or_missing_fails():
    runs = [check.read_run("one", "SCRIPT ERROR: oh no\n"), check.read_run("two", log(years=2))]
    found = check.problems(runs, [15], ["ada"], 10)
    assert "one: stopped before its end" in found
    assert any("script errors" in line for line in found)
    assert "no full run of 10 years with 15 people and seed ada" in found


def test_every_kind_it_looks_for_exists():
    kinds = {path.stem for path in (ROOT / "content/happenings").glob("*.json")}
    assert {kind for some in check.FEATURES.values() for kind in some} <= kinds
