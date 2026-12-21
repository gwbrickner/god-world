# 0010: GDScript tests use GUT

- **Date:** 2026-12-21
- **Decided by:** Graeson
- **Asked in:** live session (Phase 1 planning)

## Question

Which test framework the sim's GDScript tests use. It's a new dependency.

## Options

- **GUT 9.6.1** (bitwes/Gut, July 2026): the most widely used, with a headless command-line runner. Godot 4.7 support unverified.
- gdUnit4 6.2.3 (November 2026, with Godot 4.7 fixes in its notes): richer, but heavier, with a more involved headless runner.
- A tiny homegrown runner: no dependency, but no mocking or reporting.

## Decision

**GUT 9.6.1**, vendored in `sim/addons/gut` and run headless by `make test-sim` and CI. Issue #11 adds it and reports whether it runs cleanly on Godot 4.7.2.
