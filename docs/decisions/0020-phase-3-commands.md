# 0020: Phase 3 commands: orders end on arrival; pushback waits for Phase 4

- **Date:** 2026-12-21
- **Decided by:** Graeson
- **Asked in:** issue #51 (questions 1 and 2, "recommendation accepted")

## Decision

1. **An order is done when it's carried out.** "Everyone go to the well": they walk there, and the routine takes over from that moment (lunchtime → off to eat). To keep villagers somewhere, Graeson says so ("wait at the well until noon"), and the interpreter turns that into a timed order that ends at that time, or earlier if a need gets urgent.
2. **Pushback comes in Phase 4,** with trust, fear, memory and the thought queue. In Phase 3 every villager carries out every valid order. The cost score (decision 0015) is built in Phase 4.

## What it means for the build

- Orders in `god_orders` gain an optional end (the tick a timed order ends). Lead adds it to the contract when the Phase 3 command issues are filed.
- Phase 3's "thoughts per minute measured" comes from the interpreter's calls and the thought queue's monitor (#56), not from pushback thoughts.
