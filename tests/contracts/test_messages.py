"""Every example message passes its schemas; every invalid one fails.

Two contracts, each with its own envelope and message schemas:
  sim-brain   docs/contracts/sim-brain.md    schemas/messages/         tests/contracts/{examples,invalid}
  sim-client  docs/contracts/sim-client.md   schemas/messages/client/  tests/contracts/client/{examples,invalid}
"""

import json
from pathlib import Path

import pytest
from jsonschema import Draft202012Validator
from referencing import Registry, Resource

ROOT = Path(__file__).resolve().parents[2]
SCHEMAS = ROOT / "schemas/messages"
HERE = Path(__file__).parent

CONTRACTS = {
    "sim-brain": (SCHEMAS, HERE),
    "sim-client": (SCHEMAS / "client", HERE / "client"),
}

RESOURCES = {p: json.loads(p.read_text()) for p in SCHEMAS.rglob("*.schema.json")}
REGISTRY = Registry().with_resources((s["$id"], Resource.from_contents(s)) for s in RESOURCES.values())


def validator(schema_dir: Path, name: str) -> Draft202012Validator:
    return Draft202012Validator(RESOURCES[schema_dir / f"{name}.schema.json"], registry=REGISTRY)


def errors(schema_dir: Path, message: dict) -> list[str]:
    found = [e.message for e in validator(schema_dir, "envelope").iter_errors(message)]
    if not found:
        found = [e.message for e in validator(schema_dir, message["type"]).iter_errors(message["body"])]
    return found


def cases(kind: str):
    for name, (schema_dir, example_dir) in CONTRACTS.items():
        for path in sorted((example_dir / kind).glob("*.json")):
            yield pytest.param(schema_dir, path, id=f"{name}/{path.stem}")


@pytest.mark.parametrize("path", sorted(RESOURCES), ids=lambda p: str(p.relative_to(SCHEMAS)))
def test_schema_is_valid(path):
    Draft202012Validator.check_schema(RESOURCES[path])


@pytest.mark.parametrize("contract", sorted(CONTRACTS))
def test_every_type_has_a_schema_and_an_example(contract):
    schema_dir, example_dir = CONTRACTS[contract]
    types = validator(schema_dir, "envelope").schema["properties"]["type"]["enum"]
    examples = {json.loads(p.read_text())["type"] for p in (example_dir / "examples").glob("*.json")}
    for t in types:
        assert schema_dir / f"{t}.schema.json" in RESOURCES
        assert t in examples


@pytest.mark.parametrize(("schema_dir", "path"), cases("examples"))
def test_example_is_valid(schema_dir, path):
    assert errors(schema_dir, json.loads(path.read_text())) == []


@pytest.mark.parametrize(("schema_dir", "path"), cases("invalid"))
def test_invalid_example_fails(schema_dir, path):
    assert errors(schema_dir, json.loads(path.read_text()))
