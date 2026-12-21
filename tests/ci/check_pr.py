"""Check a PR's title and body against docs/conventions.md.

Title: `<area>: <imperative summary>`, with no issue number (GitHub adds the
PR number when it squash-merges). Body: every PR template section is present
and filled in ("n/a" counts), and the Issue section links an issue.

Reads PR_TITLE and PR_BODY from the environment, so CI never interpolates
untrusted text into a shell command.
"""

from __future__ import annotations

import os
import re
import sys

AREAS = ("engine", "brain", "content", "panel", "infra", "docs", "ci")
TITLE_RE = re.compile(rf"^({'|'.join(AREAS)}): \S.*$")
MAX_TITLE = 72
SECTIONS = (
    "What and why",
    "Issue",
    "How it was tested",
    "Risk",
    "Docs updated",
    "Decisions it depends on",
)
ISSUE_RE = re.compile(r"\b(Closes|Fixes|Resolves|Part of) #\d+\b", re.IGNORECASE)
COMMENT_RE = re.compile(r"<!--.*?-->", re.DOTALL)


def check_title(title: str) -> list[str]:
    errors = []
    if not TITLE_RE.match(title):
        errors.append(f"title must look like '<area>: <summary>', area one of {', '.join(AREAS)}")
    if len(title) > MAX_TITLE:
        errors.append(f"title is {len(title)} characters; keep it to {MAX_TITLE}")
    if re.search(r"\(#\d+\)\s*$", title):
        errors.append("title must not end in (#N): GitHub adds the PR number on squash merge")
    if title.rstrip().endswith("."):
        errors.append("title must not end with a period")
    return errors


def split_sections(body: str) -> dict[str, str]:
    body = COMMENT_RE.sub("", body)
    sections: dict[str, str] = {}
    current = None
    for line in body.splitlines():
        heading = re.match(r"^##\s+(.+?)\s*$", line)
        if heading:
            current = heading.group(1)
            sections[current] = ""
        elif current is not None:
            sections[current] += line + "\n"
    return sections


def check_body(body: str) -> list[str]:
    errors = []
    sections = split_sections(body or "")
    for name in SECTIONS:
        if name not in sections:
            errors.append(f"missing section '## {name}' (write n/a instead of deleting it)")
        elif not sections[name].strip():
            errors.append(f"section '## {name}' is empty (write n/a if it doesn't apply)")
    issue = sections.get("Issue", "")
    if "Issue" in sections and not ISSUE_RE.search(issue):
        errors.append("section '## Issue' must say 'Closes #N' (or 'Part of #N' for a tracking issue)")
    return errors


def main() -> int:
    errors = check_title(os.environ.get("PR_TITLE", "")) + check_body(os.environ.get("PR_BODY", ""))
    for e in errors:
        print(f"FAIL {e}")
    if errors:
        print("See docs/conventions.md and .github/pull_request_template.md")
        return 1
    print("PR title and body OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
