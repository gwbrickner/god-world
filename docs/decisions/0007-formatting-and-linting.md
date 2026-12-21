# 0007: Formatting and linting with all-Python tools via pre-commit

- **Date:** 2026-12-21
- **Decided by:** Graeson
- **Asked in:** live session (Phase 0 kickoff, step 5)

## Question

Which formatters and linters, for GDScript, Python, JSON, YAML and Markdown, run locally and in CI.

## Options

- **All-Python via uv**: pre-commit, gdtoolkit, ruff, pre-commit-hooks, yamllint, pymarkdownlnt. No Node. Markdown and YAML are linted, not auto-formatted.
- Python tools plus prettier and markdownlint-cli2: better auto-formatting, but adds Node.
- Linters only, no formatters.

## Decision

**All-Python via uv.** Versions are pinned in `uv.lock`, and the tools and settings are listed in `docs/conventions.md`.
