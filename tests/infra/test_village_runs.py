"""infra/village_runs.py: what the 'village runs' workflow lets in, and its table."""

import json
import sys
from pathlib import Path

import pytest
import yaml

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "infra"))

import village_runs  # noqa: E402

ENV = {"YEARS": "2", "PEOPLE": "15 30", "SEEDS": "ada bea", "FOOD": "0", "CHANGES": "{}", "LIFE": "false"}
SECTIONS = {"farming", "weather"}
LOG = """noise
RESULT {} ada
  villagers: 30 -> 27, deaths { "hunger": 3 }
  days of food: lowest 0.4, middle 12.0, at the end 20.1
  lowest days of food in each year: [4.8, 0.4]
"""
RUN = {
    "COMMIT": "abc1234",
    "SEED": "ada",
    "YEARS": "2",
    "PEOPLE": "30",
    "FOOD": "30",
    "CHANGES": "{}",
    "LIFE": "false",
}


def test_one_world_for_each_seed_and_number_of_people():
    worlds = village_runs.plan(ENV, SECTIONS)
    assert [(w["people"], w["seed"]) for w in worlds] == [(15, "ada"), (15, "bea"), (30, "ada"), (30, "bea")]
    assert worlds[0]["years"] == 2


def test_changes_can_set_numbers_and_switches():
    changes = {"weather": {"on": False}, "farming": {"food_days": 45}}
    worlds = village_runs.plan({**ENV, "CHANGES": json.dumps(changes)}, SECTIONS)
    assert json.loads(worlds[0]["changes"]) == changes


@pytest.mark.parametrize(
    "bad",
    [
        {"YEARS": "0"},
        {"YEARS": "2; ls"},
        {"PEOPLE": "500"},
        {"PEOPLE": ""},
        {"PEOPLE": "15 15"},
        {"SEEDS": "$(id)"},
        {"SEEDS": "a b c d e f g"},
        {"FOOD": "-1"},
        {"LIFE": "yes; ls"},
        {"CHANGES": "nope"},
        {"CHANGES": "[]"},
        {"CHANGES": '{"unknown": {"on": true}}'},
        {"CHANGES": '{"farming": {"food_days": "$(id)"}}'},
        {"CHANGES": '{"farming": {"$(id)": 1}}'},
    ],
)
def test_anything_else_is_turned_down(bad):
    with pytest.raises(ValueError):
        village_runs.plan({**ENV, **bad}, SECTIONS)


def test_the_table_has_the_commit_and_what_happened():
    text, is_fine = village_runs.table(LOG, RUN)
    assert is_fine
    for part in ("abc1234", "30 -> 27", '{ "hunger": 3 }', "[4.8, 0.4]", "30 days"):
        assert part in text


def test_life_reaches_every_world_and_the_table():
    worlds = village_runs.plan({**ENV, "LIFE": "true"}, SECTIONS)
    assert {w["life"] for w in worlds} == {"true"}
    lived = 'LIFE year 1: {"people": 12}\n' + LOG
    text, is_fine = village_runs.table(lived, {**RUN, "LIFE": "true"})
    assert is_fine
    assert 'LIFE year 1: {"people": 12}' in text


def test_a_run_without_a_result_or_with_errors_fails():
    assert not village_runs.table("", RUN)[1]
    assert not village_runs.table("SCRIPT ERROR: oh\n" + LOG, RUN)[1]


def test_the_workflow_can_only_read_and_never_puts_inputs_in_a_script():
    text = (ROOT / ".github/workflows/village-runs.yml").read_text(encoding="utf-8")
    flow = yaml.safe_load(text)
    assert list(flow[True]) == ["workflow_dispatch"]  # YAML reads `on` as true
    assert flow["permissions"] == {"contents": "read"}
    assert "secrets." not in text
    for job in flow["jobs"].values():
        assert "permissions" not in job
        assert job["timeout-minutes"] <= 340
        for step in job["steps"]:
            assert "${{" not in step.get("run", "")
    assert flow["jobs"]["run"]["strategy"]["max-parallel"] == 6
    ci = yaml.safe_load((ROOT / ".github/workflows/ci.yml").read_text(encoding="utf-8"))
    assert flow["env"]["GODOT_VERSION"] == ci["env"]["GODOT_VERSION"]
