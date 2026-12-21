# 0002: Python dependencies are managed with uv

- **Date:** 2026-12-21
- **Decided by:** Graeson
- **Asked in:** live session (Phase 0 kickoff)

## Question

How to manage Python dependencies for the brain service and test tooling.

## Options

- **venv + pinned requirements.txt**: nothing new to install, but no real lockfile.
- **uv**: fast, real lockfile (`uv.lock`), pins the Python version. A new tool for each agent and in CI.
- **poetry**: has a lockfile, but slower and heavier.

## Decision

**uv.** Each agent installs it to `~/.local/bin/uv` and CI uses `astral-sh/setup-uv`. The root `pyproject.toml` and `uv.lock` pin all Python tooling. `.python-version` pins Python 3.12, the version on the dev VM. Always run `uv sync --frozen` / `uv run --frozen` so the lockfile is never silently rewritten.
