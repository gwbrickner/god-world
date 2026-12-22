"""Tests for the content checker itself, so a broken checker can't pass bad content."""

import json
import shutil
from pathlib import Path

import pytest
from validate_content import REPO_ROOT, validate


@pytest.fixture
def repo(tmp_path: Path) -> tuple[Path, Path]:
    """A copy of the real content/ and schemas/ to break on purpose."""
    content = tmp_path / "content"
    schemas = tmp_path / "schemas"
    shutil.copytree(REPO_ROOT / "content", content)
    shutil.copytree(REPO_ROOT / "schemas", schemas)
    return content, schemas


def write(path: Path, data: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data), encoding="utf-8")


def test_real_content_is_valid():
    assert validate(REPO_ROOT / "content", REPO_ROOT / "schemas") == []


def test_missing_required_field_fails(repo):
    content, schemas = repo
    data = json.loads((content / "actions/bake_bread.json").read_text())
    del data["llm_hint"]
    write(content / "actions/bake_bread.json", data)
    errors = validate(content, schemas)
    assert any("llm_hint" in e for e in errors)


def test_unknown_field_fails(repo):
    content, schemas = repo
    data = json.loads((content / "actions/bake_bread.json").read_text())
    data["teleport"] = True
    write(content / "actions/bake_bread.json", data)
    assert validate(content, schemas)


def test_negative_amount_fails(repo):
    content, schemas = repo
    data = json.loads((content / "buildings/bakery.json").read_text())
    data["cost"]["wood"] = -1
    write(content / "buildings/bakery.json", data)
    assert validate(content, schemas)


def test_id_must_match_filename(repo):
    content, schemas = repo
    data = json.loads((content / "actions/bake_bread.json").read_text())
    write(content / "actions/bake_cake.json", data)
    errors = validate(content, schemas)
    assert any("must match filename" in e for e in errors)


def test_folder_without_schema_fails(repo):
    content, schemas = repo
    write(content / "spells/fireball.json", {"id": "fireball"})
    errors = validate(content, schemas)
    assert any("no schema" in e for e in errors)


def test_file_outside_type_folder_fails(repo):
    content, schemas = repo
    write(content / "loose.json", {"id": "loose"})
    assert validate(content, schemas)


def test_invalid_json_fails(repo):
    content, schemas = repo
    (content / "actions/bake_bread.json").write_text("{ not json", encoding="utf-8")
    errors = validate(content, schemas)
    assert any("not valid JSON" in e for e in errors)


def test_invalid_schema_fails(repo):
    content, schemas = repo
    write(schemas / "action.schema.json", {"type": "not-a-type"})
    errors = validate(content, schemas)
    assert any("invalid schema" in e for e in errors)


def test_villager_house_must_exist(repo):
    content, schemas = repo
    data = json.loads((content / "villagers/mira.json").read_text())
    data["house"] = "castle"
    write(content / "villagers/mira.json", data)
    assert any("is not a place" in e for e in validate(content, schemas))


def test_villager_house_must_provide_sleep(repo):
    content, schemas = repo
    data = json.loads((content / "villagers/mira.json").read_text())
    data["house"] = "well"
    write(content / "villagers/mira.json", data)
    assert any("doesn't provide 'sleep'" in e for e in validate(content, schemas))


def test_villager_family_must_be_villagers(repo):
    content, schemas = repo
    path = content / "villagers/elsie.json"
    path.write_text(json.dumps(json.loads(path.read_text()) | {"parents": ["tom", "nobody"]}))
    assert any("parent 'nobody' is not another villager" in e for e in validate(content, schemas))


def test_partners_must_name_each_other(repo):
    content, schemas = repo
    path = content / "villagers/jory.json"
    path.write_text(json.dumps(json.loads(path.read_text()) | {"partner": "mira"}))
    assert any("partner 'mira' doesn't have them as partner" in e for e in validate(content, schemas))


def test_villager_start_needs_must_be_needs(repo):
    content, schemas = repo
    data = json.loads((content / "villagers/mira.json").read_text())
    data["start_needs"] = {"courage": 40}
    write(content / "villagers/mira.json", data)
    errors = validate(content, schemas)
    assert any("courage" in e for e in errors)


def test_villager_start_need_out_of_range_fails(repo):
    content, schemas = repo
    data = json.loads((content / "villagers/mira.json").read_text())
    data["start_needs"] = {"hunger": 140}
    write(content / "villagers/mira.json", data)
    assert validate(content, schemas) != []


def forest(content: Path, resource: dict) -> None:
    place = {"id": "forest_1", "label": "Forest", "x": -20, "z": 15, "radius": 4, "provides": [], "resource": resource}
    write(content / "places/forest_1.json", place)


def test_resource_item_must_exist(repo):
    content, schemas = repo
    write(content / "items/wood.json", {"id": "wood", "label": "log", "plural": "logs", "carry": 4})
    forest(content, {"item": "gold", "minutes_per_unit": 15})
    assert any("resource item 'gold'" in e for e in validate(content, schemas))


def test_regrowth_needs_an_amount(repo):
    content, schemas = repo
    write(content / "items/wood.json", {"id": "wood", "label": "log", "plural": "logs", "carry": 4})
    forest(content, {"item": "wood", "minutes_per_unit": 15, "regrow_per_day": 5})
    assert any("regrow_per_day needs an amount" in e for e in validate(content, schemas))


def test_a_forest_with_wood_is_valid(repo):
    content, schemas = repo
    write(content / "items/wood.json", {"id": "wood", "label": "log", "plural": "logs", "carry": 4})
    forest(content, {"item": "wood", "minutes_per_unit": 15, "amount": 200, "regrow_per_day": 5})
    assert validate(content, schemas) == []


def building(content: Path, **over) -> None:
    data = {
        "id": "shed",
        "label": "shed",
        "era": "medieval",
        "requires_tech": [],
        "cost": {"wood": 10},
        "build_hours": 4,
        "workers": 2,
        "footprint": {"w": 3, "d": 3},
        "stages": ["walls", "roof"],
        "place": {"provides": []},
        **over,
    }
    write(content / "buildings/shed.json", data)


def test_building_cost_must_be_items(repo):
    content, schemas = repo
    building(content, cost={"marble": 5})
    assert any("cost has 'marble'" in e for e in validate(content, schemas))


def test_building_recipes_must_exist(repo):
    content, schemas = repo
    write(content / "items/wood.json", {"id": "wood", "label": "log", "plural": "logs", "carry": 4})
    building(content, place={"provides": [], "recipes": ["sword"]})
    assert any("recipe 'sword'" in e for e in validate(content, schemas))


def test_recipe_and_job_items_must_exist(repo):
    content, schemas = repo
    write(
        content / "recipes/sword.json", {"id": "sword", "inputs": {"iron": 2}, "outputs": {"sword": 1}, "minutes": 30}
    )
    write(content / "jobs/miner.json", {"id": "miner", "label": "miner", "kind": "gather", "items": ["gold"]})
    errors = validate(content, schemas)
    assert any("inputs has 'iron'" in e for e in errors)
    assert any("jobs/miner.json: items has 'gold'" in e for e in errors)


def test_a_gather_job_needs_items(repo):
    content, schemas = repo
    write(content / "jobs/idler.json", {"id": "idler", "label": "idler", "kind": "gather"})
    assert validate(content, schemas) != []


def tech(content: Path, tid: str, requires: list[str], era: str = "medieval", jobs: list[str] | None = None) -> None:
    write(
        content / f"techs/{tid}.json",
        {
            "id": tid,
            "label": tid,
            "era": era,
            "requires": requires,
            "cost": 100,
            "learned_by": {"jobs": jobs or []},
            "line": "a test tech",
        },
    )


def test_a_small_tech_tree_is_valid(repo):
    content, schemas = repo
    tech(content, "milling", [])
    tech(content, "writing", ["milling"], jobs=["gatherer"])
    errors = validate(content, schemas)
    assert not any(e.startswith("content/techs/") for e in errors), errors


def test_tech_requires_must_exist(repo):
    content, schemas = repo
    tech(content, "milling", [])
    tech(content, "writing", ["paper"])
    assert any("requires 'paper'" in e for e in validate(content, schemas))


def test_tech_requires_cannot_loop(repo):
    content, schemas = repo
    tech(content, "milling", ["writing"])
    tech(content, "writing", ["milling"])
    assert any("in a circle" in e for e in validate(content, schemas))


def test_tech_era_and_jobs_must_exist(repo):
    content, schemas = repo
    tech(content, "milling", [], era="stone_age", jobs=["wizard"])
    errors = validate(content, schemas)
    assert any("era 'stone_age'" in e for e in errors)
    assert any("job 'wizard'" in e for e in errors)


def test_requires_tech_must_be_a_tech_once_techs_exist(repo):
    content, schemas = repo
    tech(content, "writing", [])
    (content / "techs/milling.json").unlink(missing_ok=True)  # the real tree has it since #309
    assert any("requires_tech 'milling'" in e for e in validate(content, schemas))


def test_era_next_must_exist(repo):
    content, schemas = repo
    era = json.loads((content / "eras/renaissance.json").read_text(encoding="utf-8"))
    era["next"] = "industrial"
    write(content / "eras/renaissance.json", era)
    assert any("next 'industrial'" in e for e in validate(content, schemas))


def test_the_medieval_tree_is_whole():
    techs = {p.stem: json.loads(p.read_text()) for p in (REPO_ROOT / "content/techs").glob("*.json")}
    assert len(techs) == 30 and all(t["era"] == "medieval" for t in techs.values())
    key = json.loads((REPO_ROOT / "content/eras/medieval.json").read_text())["key_techs"]
    assert set(key) <= set(techs)
    # Every tech can be learned by somebody, but counting and writing wait for the scholar job (#272).
    assert [tid for tid, t in sorted(techs.items()) if not t["learned_by"]["jobs"]] == ["counting", "writing"]
