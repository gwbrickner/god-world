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


def test_what_changed_takes_the_first_paragraph_of_what_and_why():
    body = (
        "## What and why\n\nThe brain now answers thoughts.\nOne at a time.\n\n- more detail\n\n## Issue\nCloses #56\n"
    )
    assert status_update.what_changed(body) == "The brain now answers thoughts. One at a time."
    assert status_update.what_changed("## Issue\nCloses #1") is None
    assert status_update.what_changed("## What and why\n" + "x" * 400).endswith("…")


def test_phase_state_counts_and_groups_issues():
    def i(n, state="open", labels=(), title="engine: x"):
        return {"number": n, "state": state, "title": title, "labels": [{"name": x} for x in labels]}

    issues = [
        i(85, title="Status: Phase 3"),
        i(54, "closed"),
        i(55, "closed"),
        i(75, labels=["in-progress"]),
        i(76, labels=["ready"]),
        i(77),
        {"number": 130, "state": "closed", "title": "a PR", "pull_request": {}, "labels": []},
    ]
    assert status_update.phase_state(issues, "Phase 3") == (
        "**Phase 3 now:** 2 of 5 issues done. In progress: #75. Up next: #76. Waiting: #77."
    )
    assert "Nothing left" in status_update.phase_state([i(54, "closed")], "Phase 3")
