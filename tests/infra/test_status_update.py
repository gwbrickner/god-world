"""Tests for infra/status_update.py's decisions (no GitHub calls)."""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "infra"))
import status_update  # noqa: E402

ME = {"login": "gwbrickner"}
STRANGER = {"login": "someone-else"}


def pr(**kw):
    base = {
        "number": 40,
        "title": "docs: add the sim-client contract v1",
        "merged": True,
        "user": ME,
        "milestone": {"number": 2},
        "body": "## Issue\nCloses #19\n",
    }
    base.update(kw)
    return {"action": "closed", "pull_request": base}


def issue(action="opened", **kw):
    base = {
        "number": 68,
        "title": "engine: idle villagers wander",
        "user": ME,
        "milestone": {"number": 2},
        "labels": [],
    }
    base.update(kw)
    return {"action": action, "issue": base}


def test_merged_pr_posts_with_its_milestone():
    line, milestone = status_update.line_for("pull_request", pr())
    assert milestone == 2
    assert line == "✅ merged #40: docs: add the sim-client contract v1 (closes #19)"


def test_closed_unmerged_pr_is_skipped():
    assert status_update.line_for("pull_request", pr(merged=False)) == (None, None)


def test_pr_from_another_account_is_skipped():
    assert status_update.line_for("pull_request", pr(user=STRANGER)) == (None, None)


def test_pr_without_milestone_uses_closed_issue(monkeypatch):
    monkeypatch.setenv("GITHUB_REPOSITORY", "o/r")
    monkeypatch.setattr(status_update, "api", lambda path: {"milestone": {"number": 4}} if path.endswith("/19") else {})
    assert status_update.line_for("pull_request", pr(milestone=None))[1] == 4


def test_issue_opened_closed_and_question():
    assert status_update.line_for("issues", issue())[0] == "🆕 filed #68: engine: idle villagers wander"
    assert status_update.line_for("issues", issue("closed"))[0].startswith("✔️ closed #68")
    q = issue(labels=[{"name": "question"}])
    assert status_update.line_for("issues", q)[0].startswith("❓ question for Graeson #68")


def test_status_issues_other_actions_and_strangers_are_skipped():
    assert status_update.line_for("issues", issue(title="Status: Phase 2")) == (None, None)
    assert status_update.line_for("issues", issue("labeled")) == (None, None)
    assert status_update.line_for("issues", issue(user=STRANGER)) == (None, None)
