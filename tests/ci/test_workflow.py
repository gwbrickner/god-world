"""ci.yml and tests/sim/unit.sh: nothing gets left out by running the tests side by side."""

import os
import re
import subprocess
from pathlib import Path

import pytest
import yaml

ROOT = Path(__file__).resolve().parents[2]
JOBS = yaml.safe_load((ROOT / ".github/workflows/ci.yml").read_text())["jobs"]
UNIT = ROOT / "tests/sim/unit.sh"

# Says what GUT says after a good run of the files it's given.
GODOT = """#!/usr/bin/env bash
for one in "$@"; do
  case "$one" in -gtest=*) echo "Scripts  $(tr ',' '\\n' <<< "${one#-gtest=}" | tee -a "$SEEN" | wc -l)" ;; esac
done
echo "All tests passed!"
"""


def test_the_required_check_waits_for_every_job():
    waits = set(JOBS["ci"]["needs"])
    waits |= {JOBS[name]["needs"] for name in waits if isinstance(JOBS[name].get("needs"), str)}
    assert waits == set(JOBS) - {"ci", "publish"}
    last = JOBS["ci"]["steps"][-1]
    results = {f"${{{{ needs.{name}.result }}}}" for name in JOBS["ci"]["needs"]}
    assert results <= set(last["env"].values())


def test_only_a_label_can_skip_tests_and_only_after_all_of_them_passed():
    look = JOBS["before"]["steps"][0]
    names = re.search(r"for job in (.+); do", look["run"])[1]
    parts = [f'"unit ({part})"' for part in JOBS["unit"]["strategy"]["matrix"]["part"]]
    assert names.split(" ", 1)[0] == "linux" and names.endswith("windows")
    assert all(part in names for part in parts)
    assert look["env"]["IS_LABEL"].count("github.event.action") == 2
    for name in ("linux", "unit", "export"):
        assert JOBS[name]["if"] == "needs.before.outputs.passed != 'true'"


def run_unit(tmp_path: Path, part: str) -> tuple[subprocess.CompletedProcess, set[str]]:
    godot, seen = tmp_path / "godot", tmp_path / f"seen{part.replace('/', '')}"
    godot.write_text(GODOT)
    godot.chmod(0o755)
    env = os.environ | {"GODOT": str(godot), "UNIT_PART": part, "SEEN": str(seen)}
    result = subprocess.run([UNIT], env=env, capture_output=True, text=True, timeout=60)
    return result, set(seen.read_text().split()) if seen.exists() else set()


def test_the_parts_together_are_all_the_files(tmp_path):
    count = len(JOBS["unit"]["strategy"]["matrix"]["part"])
    parts = []
    for part in JOBS["unit"]["strategy"]["matrix"]["part"]:
        result, files = run_unit(tmp_path, f"{part}/{count}")
        assert result.returncode == 0, result.stdout + result.stderr
        parts.append(files)
    assert parts[0].isdisjoint(parts[1])
    assert set().union(*parts) == {str(path) for path in (ROOT / "tests/sim").glob("test_*.gd")}
    assert run_unit(tmp_path, "1/1")[1] == set().union(*parts)


@pytest.mark.parametrize("part", ["0/2", "3/2", "a", "1/2/3"])
def test_a_part_that_is_none_is_an_error(tmp_path, part):
    result, _ = run_unit(tmp_path, part)
    assert result.returncode == 1 and "UNIT_PART" in result.stderr
