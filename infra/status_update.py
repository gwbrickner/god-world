"""Post a short update on the matching phase's Status issue.

Run by .github/workflows/status.yml on issue and PR events, so short updates
appear without anyone having to remember them (Graeson, 2026-12-21).

    python infra/status_update.py <event name> <event.json>

A merged PR also gets a one-line summary of what changed (the start of its
"What and why") and where the phase stands now (Graeson, 2026-12-21).

Needs GH_TOKEN and GITHUB_REPOSITORY. The phase comes from the issue's or PR's
milestone, or, for a PR without one, from the first issue it closes.
"""

import json
import os
import re
import subprocess
import sys

TRUSTED = "gwbrickner"  # decision 0023: only this account counts
CLOSES = re.compile(r"\b(?:closes|fixes|resolves)\s+#(\d+)", re.IGNORECASE)


def gh(*args: str) -> str:
    return subprocess.run(["gh", *args], check=True, capture_output=True, text=True).stdout


def api(path: str) -> dict | list:
    return json.loads(gh("api", path))


def is_status_issue(issue: dict) -> bool:
    return issue["title"].startswith("Status: Phase")


def line_for(event: str, payload: dict) -> tuple[str | None, int | None]:
    """The update line and the milestone number it belongs to, or (None, None) to skip."""
    action = payload.get("action")
    if event == "pull_request":
        pr = payload["pull_request"]
        if action != "closed" or not pr.get("merged") or pr["user"]["login"] != TRUSTED:
            return None, None
        milestone = (pr.get("milestone") or {}).get("number")
        closes = CLOSES.findall(pr.get("body") or "")
        if milestone is None and closes:
            milestone = (api(f"repos/{os.environ['GITHUB_REPOSITORY']}/issues/{closes[0]}").get("milestone") or {}).get(
                "number"
            )
        done = f" (closes {', '.join('#' + n for n in closes)})" if closes else ""
        return f"✅ merged #{pr['number']}: {pr['title']}{done}", milestone
    if event == "issues":
        issue = payload["issue"]
        if is_status_issue(issue) or issue["user"]["login"] != TRUSTED:
            return None, None
        milestone = (issue.get("milestone") or {}).get("number")
        verb = {"opened": "🆕 filed", "closed": "✔️ closed", "reopened": "↩️ reopened"}.get(action)
        if verb is None:
            return None, None
        labels = {label["name"] for label in issue.get("labels", [])}
        if "question" in labels and action == "opened":
            verb = "❓ question for Graeson"
        return f"{verb} #{issue['number']}: {issue['title']}", milestone
    return None, None


SUMMARY_CHARS = 280


def what_changed(body: str) -> str | None:
    """The first paragraph or bullet of a PR's "What and why", as one short line."""
    match = re.search(r"^## What and why\s*\n(.*?)(?=^## |\Z)", body or "", re.MULTILINE | re.DOTALL)
    if not match:
        return None
    for block in re.split(r"\n\s*\n", match.group(1).strip()):
        text = " ".join(line.strip().lstrip("-*0123456789. ").strip() for line in block.splitlines()).strip()
        if text:
            return text if len(text) <= SUMMARY_CHARS else text[: SUMMARY_CHARS - 1].rstrip() + "…"
    return None


def phase_state(issues: list[dict], title: str) -> str:
    """One line on where a phase stands, from all its issues (open and closed)."""
    work = [i for i in issues if "pull_request" not in i and not is_status_issue(i)]
    done = sum(1 for i in work if i["state"] == "closed")
    open_ = sorted((i for i in work if i["state"] == "open"), key=lambda i: i["number"])

    def having(label: str) -> list[str]:
        return [f"#{i['number']}" for i in open_ if label in {lab["name"] for lab in i.get("labels", [])}]

    busy, ready = having("in-progress"), having("ready")
    waiting = [f"#{i['number']}" for i in open_ if f"#{i['number']}" not in busy + ready]
    parts = [f"**{title} now:** {done} of {len(work)} issues done."]
    if not open_:
        parts.append("Nothing left but the done-when check.")
    for name, items in (("In progress", busy), ("Up next", ready), ("Waiting", waiting)):
        if items:
            parts.append(f"{name}: {', '.join(items)}.")
    return " ".join(parts)


def status_issue_for(milestone: int) -> int | None:
    repo = os.environ["GITHUB_REPOSITORY"]
    issues = api(f"repos/{repo}/issues?milestone={milestone}&state=open&per_page=100")
    for issue in issues:
        if is_status_issue(issue) and "pull_request" not in issue:
            return issue["number"]
    return None


def main(argv: list[str]) -> int:
    event, path = argv[1], argv[2]
    with open(path, encoding="utf-8") as f:
        payload = json.load(f)
    line, milestone = line_for(event, payload)
    if line is None:
        print("status: nothing to post")
        return 0
    if milestone is None:
        print(f"status: no phase milestone, not posted: {line}")
        return 0
    number = status_issue_for(milestone)
    if number is None:
        print(f"status: no open Status issue for milestone {milestone}: {line}")
        return 0
    if event == "pull_request":
        repo = os.environ["GITHUB_REPOSITORY"]
        summary = what_changed(payload["pull_request"].get("body") or "")
        if summary:
            line += f"\n> {summary}"
        issues = api(f"repos/{repo}/issues?milestone={milestone}&state=all&per_page=100")
        title = api(f"repos/{repo}/milestones/{milestone}")["title"].split(":")[0]
        line += "\n\n" + phase_state(issues, title)
    gh("issue", "comment", str(number), "--repo", os.environ["GITHUB_REPOSITORY"], "--body", line)
    print(f"status: posted on #{number}: {line}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
