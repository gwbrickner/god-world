"""Every example message passes its schemas; every invalid one fails (docs/contracts/sim-brain.md)."""

import json
from pathlib import Path

import pytest
from jsonschema import Draft202012Validator
from referencing import Registry, Resource

ROOT = Path(__file__).resolve().parents[2]
SCHEMAS = ROOT / "schemas/messages"
HERE = Path(__file__).parent

RESOURCES = {p.name: json.loads(p.read_text()) for p in SCHEMAS.glob("*.schema.json")}
REGISTRY = Registry().with_resources((s["$id"], Resource.from_contents(s)) for s in RESOURCES.values())


def validator(name: str) -> Draft202012Validator:
    return Draft202012Validator(RESOURCES[f"{name}.schema.json"], registry=REGISTRY)


def errors(message: dict) -> list[str]:
    found = [e.message for e in validator("envelope").iter_errors(message)]
    if not found:
        found = [e.message for e in validator(message["type"]).iter_errors(message["body"])]
    return found


@pytest.mark.parametrize("name", sorted(RESOURCES))
def test_schema_is_valid(name):
    Draft202012Validator.check_schema(RESOURCES[name])


def test_every_type_has_a_schema_and_an_example():
    types = validator("envelope").schema["properties"]["type"]["enum"]
    examples = {json.loads(p.read_text())["type"] for p in (HERE / "examples").glob("*.json")}
    for t in types:
        assert f"{t}.schema.json" in RESOURCES
        assert t in examples


@pytest.mark.parametrize("path", sorted((HERE / "examples").glob("*.json")), ids=lambda p: p.stem)
def test_example_is_valid(path):
    assert errors(json.loads(path.read_text())) == []


@pytest.mark.parametrize("path", sorted((HERE / "invalid").glob("*.json")), ids=lambda p: p.stem)
def test_invalid_example_fails(path):
    assert errors(json.loads(path.read_text()))
