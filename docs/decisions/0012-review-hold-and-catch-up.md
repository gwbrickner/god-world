# 0012: Engine and brain PRs wait for review; missed ticks catch up a few at a time

- **Date:** 2026-12-21
- **Decided by:** Graeson
- **Asked in:** live session

## Questions

1. Auto-merge lands an engine or brain PR about a minute after CI goes green, before lead's risk review. How should reviews work?
2. After a server stall, the sim runs every missed tick in one burst. What should happen instead?

## Options

1. **CI holds every new engine/brain PR until lead reviews it** / review after merge / builder turns on auto-merge only after review.
2. **Catch up, a few ticks per frame** / catch up all at once / drop the missed time.

## Decision

1. **Hold until reviewed.** The `ci` job adds `hold` to every new `engine` or `brain` PR and fails. Lead removes `hold` after a clean review, which re-runs `ci`, and the PR auto-merges. A real problem keeps `hold` on.
2. **Catch up, spread out.** The server runs at most `max_catchup_ticks_per_frame` missed ticks per frame (a tunable number in `content/config/world.json`) until it's caught up. Game time is never lost.
