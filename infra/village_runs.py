"""The two small steps of .github/workflows/village-runs.yml that aren't the village itself.

    village_runs.py plan           # checks YEARS, PEOPLE, SEEDS, FOOD, CHANGES and LIFE
    village_runs.py table run.log  # turns one run's output into a Markdown table, exits 1 without a result

Everything comes in through the environment and is checked here: numbers in a range, seeds that are
plain words, and changes that only set numbers and switches of sections the config has.
"""

import json
import os
import re
import sys
from collections.abc import Mapping
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MAX_WORLDS = 12
SEED_RE = re.compile(r"[a-z0-9]{1,20}")
KEY_RE = re.compile(r"[a-z][a-z0-9_]{0,40}")


def number(name: str, text: str, low: int, high: int) -> int:
    if not re.fullmatch(r"[0-9]{1,3}", text) or not low <= int(text) <= high:
        raise ValueError(f"{name} must be a whole number from {low} to {high}")
    return int(text)


def check_changes(changes: object, sections: set[str]) -> None:
    if not isinstance(changes, dict) or not set(changes) <= sections:
        raise ValueError("changes must be a JSON object with sections of the config")

    def check(value: object) -> None:
        if isinstance(value, dict):
            for key, inner in value.items():
                if not KEY_RE.fullmatch(key):
                    raise ValueError("changes has a name that isn't one of the config's")
                check(inner)
        elif not isinstance(value, (bool, int, float)):
            raise ValueError("changes can only set numbers and true or false")

    check(changes)


def plan(env: Mapping[str, str], sections: set[str]) -> list[dict]:
    """One entry for each world. Raises ValueError for anything that isn't allowed."""
    years = number("years", env["YEARS"], 1, 20)
    food = number("food", env["FOOD"], 0, 60)
    people = [number("people", one, 5, 60) for one in env["PEOPLE"].split()]
    seeds = env["SEEDS"].split()
    if not all(SEED_RE.fullmatch(seed) for seed in seeds):
        raise ValueError("seeds must be words of small letters and digits")
    if env["LIFE"] not in ("true", "false"):
        raise ValueError("life must be true or false")
    changes = json.loads(env["CHANGES"])
    check_changes(changes, sections)
    if len(set(people)) < len(people) or len(set(seeds)) < len(seeds):
        raise ValueError("the same world twice")
    worlds = [
        {
            "years": years,
            "people": count,
            "seed": seed,
            "food": food,
            "changes": json.dumps(changes),
            "life": env["LIFE"],
        }
        for count in people
        for seed in seeds
    ]
    if not 0 < len(worlds) <= MAX_WORLDS:
        raise ValueError(f"between 1 and {MAX_WORLDS} worlds, not {len(worlds)}")
    return worlds


def found(pattern: str, log: str) -> str:
    match = re.search(pattern, log)
    return match[1].strip() if match else "?"


def table(log: str, env: Mapping[str, str]) -> tuple[str, bool]:
    """The table, and whether the run got to its end without script errors."""
    errors = len(re.findall(r"^SCRIPT ERROR", log, re.MULTILINE))
    is_done = "\nRESULT " in f"\n{log}"
    cells = {
        "Commit": env["COMMIT"],
        "Seed": env["SEED"],
        "Years": env["YEARS"],
        "Food at first": f"{env['FOOD']} days" if env["FOOD"] != "0" else "usual",
        "Changes": f"`{env['CHANGES']}`",
        "People": found(r"villagers: (\d+ -> \d+)", log),
        "Deaths": found(r"deaths (\{.*\})", log),
        "Days of food": found(r"days of food: (.*)", log),
        "Lowest each year": found(r"lowest days of food in each year: (.*)", log),
        "Life goes on": "yes" if env["LIFE"] == "true" else "no",
        "Script errors": str(errors),
    }
    lines = [
        f"### {env['PEOPLE']} people, {env['SEED']}{'' if is_done else ': no result'}",
        "",
        f"| {' | '.join(cells)} |",
        f"|{' --- |' * len(cells)}",
        f"| {' | '.join(cells.values())} |",
        "",
    ]
    if is_done:
        life = [line for line in log.splitlines() if line.startswith("LIFE ")]
        result = log[log.index("RESULT ") :].strip()
        lines += ["```", *(line for line in life if line not in result), result, "```", ""]
    return "\n".join(lines), is_done and errors == 0


def main() -> None:
    if sys.argv[1:] == ["plan"]:
        config = json.loads((ROOT / "content/config/world.json").read_text(encoding="utf-8"))
        try:
            print(f"worlds={json.dumps(plan(os.environ, set(config)))}")
        except ValueError as error:
            sys.exit(f"::error::{error}")
    elif len(sys.argv) == 3 and sys.argv[1] == "table":
        path = Path(sys.argv[2])
        log = path.read_text(encoding="utf-8", errors="replace") if path.exists() else ""
        text, is_fine = table(log, os.environ)
        print(text)
        sys.exit(0 if is_fine else 1)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
