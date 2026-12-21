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
