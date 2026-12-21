# 0014: Sim-client contract v1

- **Date:** 2026-12-21
- **Decided by:** lead (contracts are lead's call, decision 0013)
- **Asked in:** issue #19

## Decision

`docs/contracts/sim-client.md`, with schemas in `schemas/messages/client/`:

- The client dials the sim over WebSocket. Same envelope as sim-brain (decision 0008), so both sides share one parser.
- On connect the sim sends `welcome`, then `world_static` (island, places, villager list), then a `snapshot` after each tick, capped at 4 a second (placeholder). Only the newest snapshot goes to a slow client.
- The client blends villagers between the last two snapshots (about one tick behind) for smooth movement, rather than the sim streaming at a high rate.
- The inspector asks for one villager's details with `inspect` and gets `villager_detail`, both only while it's open.

Watch-only, per Graeson's Phase 1 design (decision 0009). Phase 3 adds commands.

## Amended

2026-12-21: `set_speed` and the `speed` field were added for Phase 2 (decision 0016), before anything was built against v1, so `v` stays 1.

2026-12-21: the snap rule now tests the tick gap (snap unless the new snapshot is 1 or 2 ticks later), not a 10 m distance, which made about 90% of walks teleport (builder's measurement on #21).
