"""infra/notify.sh argument checks (dry-run only: tests never send a real push)."""

import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
URL = "https://github.com/gwbrickner/god-world/issues/24"


def run(*args, topic_file):
    env = {"PATH": "/usr/bin:/bin", "GODWORLD_NTFY_TOPIC_FILE": str(topic_file)}
    return subprocess.run([ROOT / "infra/notify.sh", *args], capture_output=True, text=True, env=env)


def test_dry_run_ok(tmp_path):
    topic = tmp_path / "topic"
    topic.write_text("godworld-test\n")
    r = run("question", "#19 needs your approval", URL, "--dry-run", topic_file=topic)
    assert r.returncode == 0, r.stderr
    assert "question for you" in r.stdout and "godworld-test" not in r.stdout


def test_unknown_kind_rejected(tmp_path):
    assert run("party", "x", URL, "--dry-run", topic_file=tmp_path / "t").returncode == 2


def test_multiline_summary_rejected(tmp_path):
    assert run("report", "a\nb", URL, "--dry-run", topic_file=tmp_path / "t").returncode == 2


def test_non_repo_url_rejected(tmp_path):
    assert run("report", "x", "https://example.com", "--dry-run", topic_file=tmp_path / "t").returncode == 2


def test_missing_topic_fails_loudly(tmp_path):
    r = run("report", "x", URL, "--dry-run", topic_file=tmp_path / "missing")
    assert r.returncode == 1 and "NOT sent" in r.stderr
