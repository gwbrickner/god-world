# 0010: GDScript tests use GUT

- **Date:** 2026-12-21
- **Decided by:** Graeson
- **Asked in:** live session (Phase 1 planning)

## Question

Which test framework the sim's GDScript tests use. It's a new dependency.

## Options

- **GUT** (bitwes/Gut): the most widely used, with a headless command-line runner.
- gdUnit4 6.2.3 (November 2026, with Godot 4.7 fixes in its notes): richer, but heavier, with a more involved headless runner.
- A tiny homegrown runner: no dependency, but no mocking or reporting.

## Decision

**GUT 9.7.1**, vendored in `sim/addons/gut` and run headless by `make test-sim` and CI. Issue #11 adds it.

**Correction (2026-12-21):** this note first said 9.6.1, because GitHub marks that as GUT's "latest" release. GUT's README lists **9.7.1 (its `godot_4_7` branch) for Godot 4.7.x**; 9.6.x is for Godot 4.6. The builder caught it, and Graeson passed the change on.
