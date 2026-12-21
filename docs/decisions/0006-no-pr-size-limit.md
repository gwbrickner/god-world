# 0006: No PR line-count limit

- **Date:** 2026-12-21
- **Decided by:** Graeson
- **Asked in:** live session (Phase 0)

## Question

The Phase 0 kickoff started CI with a 400 changed-line PR limit (content/ and lockfiles excluded). Keep it, change it, or drop it?

## Options

- Keep 400, but skip docs and templates.
- Raise it to 800 for all PRs.
- Keep 400 plus a `size-ok` override label.
- **No limit.**

## Decision

**No limit.** CI no longer counts lines. PRs stay small through "one issue per PR" and issues sized for one PR. CLAUDE.md and the design doc's "Small PRs" guardrail were updated to match.
