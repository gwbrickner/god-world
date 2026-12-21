"""Fail a PR whose diff is over the size limit (CLAUDE.md: "Stay small").

Counts added + deleted lines between the merge base of BASE and HEAD, skipping
content/ (data files) and lockfiles. Binary files count as 0 lines.

Usage: python tests/ci/check_pr_size.py BASE_REF HEAD_REF [--limit N]
"""

from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import PurePosixPath

DEFAULT_LIMIT = 400
EXCLUDED_DIRS = ("content/",)
LOCKFILES = {
    "uv.lock",
    "package-lock.json",
    "npm-shrinkwrap.json",
    "yarn.lock",
    "pnpm-lock.yaml",
    "poetry.lock",
    "Cargo.lock",
}


def is_excluded(path: str) -> bool:
    return path.startswith(EXCLUDED_DIRS) or PurePosixPath(path).name in LOCKFILES


def parse_numstat(numstat: str) -> list[tuple[str, int]]:
    """Parse `git diff --numstat` output into (path, changed_lines)."""
    rows = []
    for line in numstat.splitlines():
        if not line.strip():
            continue
        added, deleted, path = line.split("\t", 2)  # --no-renames: plain paths only
        lines = 0 if added == "-" else int(added) + int(deleted)
        rows.append((path, lines))
    return rows


def count(rows: list[tuple[str, int]]) -> tuple[int, int]:
    counted = sum(n for p, n in rows if not is_excluded(p))
    skipped = sum(n for p, n in rows if is_excluded(p))
    return counted, skipped


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("base")
    parser.add_argument("head")
    parser.add_argument("--limit", type=int, default=DEFAULT_LIMIT)
    args = parser.parse_args(argv)

    numstat = subprocess.run(
        ["git", "diff", "--numstat", "--no-renames", f"{args.base}...{args.head}"],
        check=True,
        capture_output=True,
        text=True,
    ).stdout
    counted, skipped = count(parse_numstat(numstat))
    print(f"PR size: {counted} changed lines (limit {args.limit}); {skipped} skipped in content/ and lockfiles")
    if counted > args.limit:
        print("FAIL: PR is over the size limit. Split it into smaller issues.")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
