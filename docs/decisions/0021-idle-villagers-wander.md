# 0021: Villagers with nothing to do wander

- **Date:** 2026-12-21
- **Decided by:** Graeson (the behavior); lead (how it's built, placeholder numbers)
- **Asked in:** live session (issue #51, question 3)

## Decision

When no need or bedtime calls, a villager strolls to a nearby place (the well, a neighbour's house, the food store), lingers there a while, then picks another. Wandering scores lowest of all, so any need below its `act_below`, a talk or bedtime interrupts it.

## Lead's calls

- Placeholders in `content/config/world.json`: `wander_radius` 30 m (places within this distance of the villager's house) and `wander_linger_minutes` 30.
- The choice is **deterministic**, with no random number generator: it's picked from the villager id and the tick, so the same world always plays out the same way and save then load stays identical.
- A villager doesn't pick the place they're already at, and never wanders during bedtime.
