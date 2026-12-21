# 0016: Phase 2 (Time) scope

- **Date:** 2026-12-21
- **Decided by:** Graeson (game design); lead (placeholder numbers, how it's built)
- **Asked in:** live session

## Graeson's calls

1. **Fast-forward control: both.** The PC client has a fast-forward toggle that stays on until turned off, plus "until" targets that drop back to normal on their own: until morning, until next season, or for N game days.
2. **Closing the client drops to idle.** When the last client disconnects, the world goes to idle speed, and any fast-forward (toggle or target) is cancelled. Reconnecting starts at normal speed.
3. **Light detail when nobody watches.** With no client connected, the whole world runs at the light detail level. Any connected client puts it back to full.
4. **Hopping takes the walk time.** At light detail a walking villager isn't moved step by step. They arrive at the destination on the same tick a full-detail walk would have, so routines and timing are identical at both levels.

## Lead's calls (placeholders, in `content/config/world.json`)

| Speed | Real seconds per tick | 1 game day takes |
| --- | --- | --- |
| Idle | 15 | 6 real hours |
| Normal | 5 | 2 real hours |
| Fast-forward | 0.8 | about 19 real minutes |

- "Morning" is 06:00 (the default schedule's wake time).
- A client that connects mid-hop sees the villager at the point of the path they'd have reached by then.
- Speed changes go through the sim-client contract (`set_speed`, decision 0014 amended). Phase 6 adds the same control to the phone panel.
