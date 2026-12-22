"""Phase 7.5's "done when", the Living world (decision 0046, #351). Not run in CI: it takes hours.

    uv run --frozen python -u infra/phase75_check.py --logs <folder> | tee phase75.md
    uv run --frozen python -u infra/phase75_check.py --fast | tee phase75.md
    uv run --frozen python -u infra/phase75_check.py --days 3 | tee -a phase75.md   # on staging, as lead

--logs reads finished runs of tests/sim/year.gd: every run.log below the folder, as
`gh run download` leaves them after the "village runs" workflow. That's the usual way, so that
the runs don't need the dev server.

--fast does the runs itself, one after another: each number of people with each seed, for so many
game years, with every hazard on and no model. Hours of work for one core.

Either way it prints a Markdown report: people, the lowest days of food of each year, deaths by
cause, the time a tick took, and how often each feature showed up, so that one that never happens
gets noticed. It exits with 1 when a village died out, a run is missing or stopped early, or a
script had an error. A feature that nobody saw is a warning, not a failure.

--days N watches the staging world with the real model, like infra/phase7_check.py.
"""

import argparse
import asyncio
import json
import os
import re
import subprocess
import sys
from collections import Counter
from collections.abc import Iterable
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "infra"))

import phase7_check  # noqa: E402

YEARS = 10
PEOPLE = (15, 30)
SEEDS = ("ada", "bea", "cleo")

# Feature -> the kinds in content/happenings/ that show it.
FEATURES = {
    "accidents": ("hurt",),
    "sickness": ("sickness",),
    "feuds and quarrels": ("feud", "quarrel"),
    "guilds": ("guild",),
    "taboos": ("taboo",),
    "mistakes": ("mistake",),
    "low tide finds": ("find",),
    "storms": ("storm",),
    "droughts": ("drought",),
    "floods": ("flood",),
    "cold homes": ("cold_house",),
    "livestock": ("animals_came",),
    "animals that got out": ("animals_loose",),
    "dogs": ("dog_came",),
    "rats": ("rats",),
    "geese": ("geese", "nest_found"),
    "inheritance": ("inherited", "heirloom"),
    "debts": ("borrowed",),
    "weddings": ("wedding",),
    "births": ("birth",),
    "newcomers": ("arrival",),
    "wells running low": ("wells_low",),
}


# These need a model, or a village that may grow, so the usual runs can't show them. Staging can.
NOT_IN_THESE_RUNS = ("weddings", "births", "newcomers")


@dataclass
class Run:
    name: str
    data: dict | None = None  # year.gd's DATA line, or None if it didn't get that far
    errors: list[str] = field(default_factory=list)


def read_run(name: str, log: str) -> Run:
    run = Run(name, errors=re.findall(r"^SCRIPT ERROR.*", log, re.MULTILINE))
    if match := re.search(r"^DATA (\{.*\})$", log, re.MULTILINE):
        run.data = json.loads(match[1])
    return run


def turned_off(changes: dict) -> bool:
    """Whether a run had something switched off, so that it isn't the whole Living world."""
    return any(turned_off(value) if isinstance(value, dict) else value is False for value in changes.values())


def problems(runs: list[Run], people: Iterable[int], seeds: Iterable[str], years: float) -> list[str]:
    """What makes the check fail."""
    found = []
    for run in runs:
        if run.data is None:
            found.append(f"{run.name}: stopped before its end")
        elif run.data["people"][1] == 0:
            found.append(f"{run.name}: the village died out")
        if run.errors:
            found.append(f"{run.name}: {len(run.errors)} script errors, the first: `{run.errors[0][:200]}`")
    done = {
        (run.data["people"][0], run.data["seed"])
        for run in runs
        if run.data and run.data["years"] >= years and not turned_off(run.data["changes"])
    }
    for count in people:
        for seed in seeds:
            if (count, seed) not in done:
                found.append(f"no full run of {years:g} years with {count} people and seed {seed}")
    return found


def report(runs: list[Run], found: list[str]) -> str:
    done = sorted((r.data for r in runs if r.data), key=lambda d: (d["people"][0], d["seed"]))
    out = [
        "## Phase 7.5 check, the Living world (no model)",
        "",
        "| People | Seed | Years | At the end | Deaths | Lowest food in days, each year | Animals | ms per tick "
        "| Changed |",
        "| --- | --- | --- | --- | --- | --- | --- | --- | --- |",
    ]
    for data in done:
        deaths = ", ".join(f"{n} {cause}" for cause, n in sorted(data["deaths"].items())) or "none"
        food = ", ".join(f"{days:g}" for days in data["lowest_food"])
        out.append(
            f"| {data['people'][0]} | {data['seed']} | {data['years']:g} | {data['people'][1]} | {deaths} "
            f"| {food} | {data['animals']} | {data['ms_per_tick']:g} "
            f"| {json.dumps(data['changes']) if data['changes'] else 'nothing'} |"
        )
    out += ["", "The richest home at the end of each year, as so many times the middle one, and children born into"]
    out += ["a home with days of work to pay back:", ""]
    for data in done:
        wealth = ", ".join(f"{times:g}" for times in data["wealth"])
        out.append(f"- {data['people'][0]} {data['seed']}: {wealth}; {data['born_into_debt']}")
    names = [f"{d['people'][0]} {d['seed']}" for d in done]
    out += ["", "How often each feature showed up:", "", f"| Feature | {' | '.join(names)} |"]
    out.append(f"| --- |{' --- |' * len(done)}")
    never = []
    for feature, kinds in FEATURES.items():
        counts = [sum(Counter(d["happened"])[kind] for kind in kinds) for d in done]
        out.append(f"| {feature} | {' | '.join(map(str, counts))} |")
        if not any(counts) and feature not in NOT_IN_THESE_RUNS:
            never.append(feature)
    out += ["", f"⚠️ Never seen: {', '.join(never)}." if never else "Every feature showed up at least once.", ""]
    missing = ", ".join(NOT_IN_THESE_RUNS)
    out += [f"These runs can't show {missing}: they need the model, or a village that grows.", ""]
    out += [f"- ❌ {line}" for line in found]
    out.append("\n**Some parts failed.**" if found else "**All parts passed.**")
    return "\n".join(out)


def run_villages(args: argparse.Namespace) -> list[Run]:
    runs = []
    for count in args.people:
        for seed in args.seeds:
            command = [os.environ.get("GODOT", "godot"), "--headless", "--path", str(ROOT / "sim")]
            command += ["-s", str(ROOT / "tests/sim/year.gd"), "--", f"{args.years:g}", "{}", seed, str(count)]
            result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            runs.append(read_run(f"{count} people, {seed}", result.stdout))
            print(f"<!-- {runs[-1].name}: {'done' if runs[-1].data else 'no result'} -->", flush=True)
    return runs


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    what = parser.add_mutually_exclusive_group(required=True)
    what.add_argument("--logs", type=Path, help="a folder with the run.log files of finished runs")
    what.add_argument("--fast", action="store_true", help="do the runs here")
    what.add_argument("--days", type=float, help="watch staging for this many game days")
    parser.add_argument("--years", type=float, default=YEARS)
    parser.add_argument("--people", type=int, nargs="+", default=PEOPLE)
    parser.add_argument("--seeds", nargs="+", default=SEEDS)
    parser.add_argument("--client", default=phase7_check.CLIENT, help="staging's client address")
    parser.add_argument("--stats", default=phase7_check.STATS, help="staging brain's /v1/stats")
    parser.add_argument("--thought-log", type=Path, default=phase7_check.STAGING / "thoughts/thoughts.jsonl")
    parser.add_argument("--retry-seconds", type=float, default=10, help="between tries to reconnect")
    args = parser.parse_args()
    if args.days is not None:
        sys.exit(asyncio.run(phase7_check.run_staging(args, "Phase 7.5")))
    if args.fast:
        runs = run_villages(args)
    else:
        logs = sorted(args.logs.rglob("run.log"))
        runs = [read_run(p.parent.name, p.read_text(encoding="utf-8", errors="replace")) for p in logs]
    found = problems(runs, args.people, args.seeds, args.years)
    print(report(runs, found), flush=True)
    sys.exit(1 if found else 0)


if __name__ == "__main__":
    main()
