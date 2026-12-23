"""Validate every content file against its JSON Schema.

Layout (docs/decisions/0004-content-layout.md):
  content/<type>s/<id>.json  is checked against  schemas/<type>.schema.json
  e.g. content/actions/bake_bread.json -> schemas/action.schema.json

Rules checked:
  - every schema in schemas/ is itself a valid draft 2020-12 schema
  - every .json file sits exactly one folder deep under content/
  - its folder has a matching schema
  - it parses as JSON and passes the schema
  - its "id" equals its filename (without .json)
  - cross-file references hold (see check_references)

Usage: python tests/content/validate_content.py [--content DIR] [--schemas DIR]
Exits 0 when everything passes, 1 otherwise.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from jsonschema import Draft202012Validator
from jsonschema.exceptions import SchemaError

REPO_ROOT = Path(__file__).resolve().parents[2]


def schema_name_for(folder: str) -> str:
    """content/actions -> action.schema.json"""
    singular = folder[:-1] if folder.endswith("s") else folder
    return f"{singular}.schema.json"


def load_schemas(schemas_dir: Path, errors: list[str]) -> dict[str, Draft202012Validator]:
    validators: dict[str, Draft202012Validator] = {}
    for path in sorted(schemas_dir.glob("*.schema.json")):
        try:
            schema = json.loads(path.read_text(encoding="utf-8"))
            Draft202012Validator.check_schema(schema)
        except (json.JSONDecodeError, SchemaError) as exc:
            errors.append(f"{path}: invalid schema: {exc}")
            continue
        validators[path.name] = Draft202012Validator(schema)
    return validators


def validate(content_dir: Path, schemas_dir: Path) -> list[str]:
    errors: list[str] = []
    validators = load_schemas(schemas_dir, errors)

    for path in sorted(content_dir.rglob("*.json")):
        rel = path.relative_to(content_dir)
        if len(rel.parts) != 2:
            errors.append(f"{path}: content files must be content/<type>/<id>.json")
            continue

        schema_file = schema_name_for(rel.parts[0])
        validator = validators.get(schema_file)
        if validator is None:
            errors.append(f"{path}: no schema {schemas_dir / schema_file} for folder '{rel.parts[0]}'")
            continue

        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except json.JSONDecodeError as exc:
            errors.append(f"{path}: not valid JSON: {exc}")
            continue

        for err in sorted(validator.iter_errors(data), key=lambda e: list(e.path)):
            where = "/".join(str(p) for p in err.path) or "(root)"
            errors.append(f"{path}: {where}: {err.message}")

        if isinstance(data, dict) and data.get("id") != path.stem:
            errors.append(f"{path}: id {data.get('id')!r} must match filename {path.stem!r}")

    errors.extend(check_references(content_dir))
    return errors


def load_folder(content_dir: Path, folder: str) -> dict[str, dict]:
    """All parseable objects in content/<folder>/, by id. Bad files are reported elsewhere."""
    found = {}
    for path in sorted((content_dir / folder).glob("*.json")):
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except json.JSONDecodeError:
            continue
        if isinstance(data, dict):
            found[path.stem] = data
    return found


def check_references(content_dir: Path) -> list[str]:
    """Rules a single-file schema can't express."""
    errors = []
    places = load_folder(content_dir, "places")
    needs = load_folder(content_dir, "needs")
    villagers = load_folder(content_dir, "villagers")
    for vid in set(villagers) & {"god", "nature", "unknown"}:
        errors.append(f"content/villagers/{vid}.json: {vid!r} is what a happening's cause can be, not a villager's id")
    for vid, villager in villagers.items():
        for need in villager.get("start_needs", {}):
            if need not in needs:
                errors.append(
                    f"content/villagers/{vid}.json: start_needs has {need!r}, which is not a need in content/needs/"
                )
        house = villager.get("house")
        if house not in places:
            errors.append(f"content/villagers/{vid}.json: house {house!r} is not a place in content/places/")
        elif "sleep" not in places[house].get("provides", []):
            errors.append(f"content/villagers/{vid}.json: house {house!r} doesn't provide 'sleep'")
        for parent in villager.get("parents", []):
            if parent not in villagers or parent == vid:
                errors.append(f"content/villagers/{vid}.json: parent {parent!r} is not another villager")
        partner = villager.get("partner")
        if partner is not None and (partner == vid or villagers.get(partner, {}).get("partner") != vid):
            errors.append(f"content/villagers/{vid}.json: partner {partner!r} doesn't have them as partner")
    items = load_folder(content_dir, "items")
    for pid, place in places.items():
        resource = place.get("resource")
        if resource is None:
            continue
        if resource.get("item") not in items:
            errors.append(f"content/places/{pid}.json: resource item {resource.get('item')!r} is not in content/items/")
        if "regrow_per_day" in resource and "amount" not in resource:
            errors.append(f"content/places/{pid}.json: regrow_per_day needs an amount")
        if "job" in resource and resource["job"] not in load_folder(content_dir, "jobs"):
            errors.append(f"content/places/{pid}.json: resource job {resource['job']!r} is not in content/jobs/")
    recipes = load_folder(content_dir, "recipes")

    def need_items(where: str, field: str, ids) -> None:
        for item in ids:
            if item not in items:
                errors.append(f"{where}: {field} has {item!r}, which is not in content/items/")

    def need_recipes(where: str, ids) -> None:
        for rid in ids:
            if rid not in recipes:
                errors.append(f"{where}: recipe {rid!r} is not in content/recipes/")

    for bid, building in load_folder(content_dir, "buildings").items():
        need_items(f"content/buildings/{bid}.json", "cost", building.get("cost", {}))
        need_recipes(f"content/buildings/{bid}.json", building.get("place", {}).get("recipes", []))
    for wid, power in load_folder(content_dir, "powers").items():
        need_items(f"content/powers/{wid}.json", "gives", power.get("gives", {}))
    for rid, recipe in recipes.items():
        need_items(f"content/recipes/{rid}.json", "inputs", recipe.get("inputs", {}))
        need_items(f"content/recipes/{rid}.json", "outputs", recipe.get("outputs", {}))
    for jid, job in load_folder(content_dir, "jobs").items():
        need_items(f"content/jobs/{jid}.json", "items", job.get("items", []))
        need_recipes(f"content/jobs/{jid}.json", job.get("recipes", []))
    techs = load_folder(content_dir, "techs")
    eras = load_folder(content_dir, "eras")
    for tid, tech in techs.items():
        for req in tech.get("requires", []):
            if req not in techs:
                errors.append(f"content/techs/{tid}.json: requires {req!r}, which is not in content/techs/")
        if eras and tech.get("era") not in eras:
            errors.append(f"content/techs/{tid}.json: era {tech.get('era')!r} is not in content/eras/")
        for jid in tech.get("learned_by", {}).get("jobs", []):
            if jid not in load_folder(content_dir, "jobs"):
                errors.append(f"content/techs/{tid}.json: job {jid!r} is not in content/jobs/")
    for eid, era in eras.items():
        if era.get("next") is not None and era["next"] not in eras:
            errors.append(f"content/eras/{eid}.json: next {era['next']!r} is not in content/eras/")
        if techs:
            for key in era.get("key_techs", []):
                if key not in techs:
                    errors.append(f"content/eras/{eid}.json: key tech {key!r} is not in content/techs/")
    if techs:
        seen: dict[str, int] = {}

        def visit(tid: str) -> bool:
            if seen.get(tid) == 1:
                return False
            if seen.get(tid) == 2:
                return True
            seen[tid] = 1
            ok = all(visit(r) for r in techs[tid].get("requires", []) if r in techs)
            seen[tid] = 2
            return ok

        for tid in techs:
            if not visit(tid):
                errors.append(f"content/techs/{tid}.json: its requires go round in a circle")
                break
        for folder in ("buildings", "recipes", "actions"):
            for cid, item in load_folder(content_dir, folder).items():
                for req in item.get("requires_tech", []):
                    if req not in techs:
                        errors.append(f"content/{folder}/{cid}.json: requires_tech {req!r} is not in content/techs/")
    config = load_folder(content_dir, "config").get("world", {})
    buildings = load_folder(content_dir, "buildings")
    for sid, start in load_folder(content_dir, "starts").items():
        where = f"content/starts/{sid}.json"
        listed = start.get("places", [])
        for pid in listed:
            if pid not in places:
                errors.append(f"{where}: {pid!r} is not in content/places/")
        if "well" not in listed:
            errors.append(f"{where}: places needs 'well', where the village meets")
        named = {
            "names": start.get("names", {}),
            "looks": start.get("looks", {}),
            "stock": [start.get("stock", {}).get("place")],
        }
        if "shelter" in start:
            named["shelter"] = [start["shelter"].get("place")]
        for field, ids in named.items():
            for pid in ids:
                if pid not in listed:
                    errors.append(f"{where}: {field} has {pid!r}, which is not one of its places")
        need_items(where, "stock", start.get("stock", {}).get("items", {}))
        need_items(where, "shelter", start.get("shelter", {}).get("gives", {}))
        for bid in start.get("once", []):
            if bid not in buildings:
                errors.append(f"{where}: once has {bid!r}, which is not in content/buildings/")
        if sid == "village" and config:
            stock = {start.get("stock", {}).get("place"): start.get("stock", {}).get("items")}
            if stock != config.get("starting_stock"):
                errors.append(f"{where}: stock isn't the config's starting_stock")
    need_items("content/config/world.json", "economy.stock_targets", config.get("economy", {}).get("stock_targets", {}))
    return errors


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--content", type=Path, default=REPO_ROOT / "content")
    parser.add_argument("--schemas", type=Path, default=REPO_ROOT / "schemas")
    args = parser.parse_args(argv)

    errors = validate(args.content, args.schemas)
    count = len(list(args.content.rglob("*.json")))
    if errors:
        for line in errors:
            print(f"FAIL {line}")
        print(f"\n{len(errors)} problem(s) in {count} content file(s)")
        return 1
    print(f"OK: {count} content file(s) valid")
    return 0


if __name__ == "__main__":
    sys.exit(main())
