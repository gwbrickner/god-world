"""infra/usage-check.sh: Graeson's stop at 95% of the week (decisions 0029 and 0055)."""

import json
import os
import subprocess
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def check(tmp_path: Path, week: dict | None, age: float = 0, **env: str) -> subprocess.CompletedProcess:
    file = tmp_path / "usage.json"
    if week is not None:
        file.write_text(json.dumps({"rate_limits": {"seven_day": week}}))
        os.utime(file, (time.time() - age, time.time() - age))
    return subprocess.run(
        [ROOT / "infra/usage-check.sh"],
        env={
            **os.environ,
            "GODWORLD_USAGE_FILE": str(file),
            "GODWORLD_USAGE_LIMIT_FILE": str(tmp_path / "limit"),
            **env,
        },
        capture_output=True,
        text=True,
    )


def soon() -> float:
    return time.time() + 3600


def test_under_the_limit(tmp_path):
    r = check(tmp_path, {"used_percentage": 42.4, "resets_at": soon()})
    assert r.returncode == 0
    assert "42%" in r.stdout


def test_at_the_limit(tmp_path):
    assert check(tmp_path, {"used_percentage": 95, "resets_at": soon()}).returncode == 3


def test_over_the_limit_stays_over_even_when_old(tmp_path):
    assert check(tmp_path, {"used_percentage": 97, "resets_at": soon()}, age=86400).returncode == 3


def test_over_the_limit_ends_when_the_week_resets(tmp_path):
    assert check(tmp_path, {"used_percentage": 97, "resets_at": time.time() - 1}).returncode == 4


def test_an_old_reading_under_the_limit_is_unknown(tmp_path):
    assert check(tmp_path, {"used_percentage": 42, "resets_at": soon()}, age=3600).returncode == 4


def test_no_snapshot_or_no_weekly_figure_is_unknown(tmp_path):
    assert check(tmp_path, None).returncode == 4
    (tmp_path / "usage.json").write_text("{}")
    assert check(tmp_path, None).returncode == 4


def test_the_limit_can_be_changed(tmp_path):
    week = {"used_percentage": 50, "resets_at": soon()}
    assert check(tmp_path, week, GODWORLD_USAGE_LIMIT="40").returncode == 3


def test_one_account_can_have_its_own_limit(tmp_path):
    (tmp_path / "limit").write_text("60\n")
    assert check(tmp_path, {"used_percentage": 59, "resets_at": soon()}).returncode == 0
    assert check(tmp_path, {"used_percentage": 60, "resets_at": soon()}).returncode == 3


def test_the_snapshot_saves_its_input_and_prints_the_week(tmp_path):
    file = tmp_path / "usage.json"
    data = json.dumps({"rate_limits": {"seven_day": {"used_percentage": 12.6}}})
    r = subprocess.run(
        [ROOT / "infra/usage-snapshot.sh"],
        input=data,
        env={**os.environ, "GODWORLD_USAGE_FILE": str(file)},
        capture_output=True,
        text=True,
    )
    assert r.stdout.strip() == "week 13%"
    assert json.loads(file.read_text()) == json.loads(data)
