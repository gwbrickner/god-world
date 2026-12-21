# 0019: Lonely villagers go and find company

- **Date:** 2026-12-21
- **Decided by:** Graeson
- **Asked in:** issue #17, answered in a live builder session

## Question

Two villagers near each other with low social talk. What happens when a lonely villager has nobody in reach? In a three-day test, two villagers who both wanted to talk stood 4 m apart and stayed at social 0.

## Options

- **Seek company:** walk to the closest villager who also wants to talk.
- Raise `talk_radius`: content only, but it can still happen to people at different places.
- Let a lonely villager talk to anyone idle in reach, lonely or not.

## Decision

**Seek company.** A lonely villager with nobody in reach walks to the closest villager who has nothing to do and also wants to talk, and stands beside them. The one being visited stays put. Both still have to want to talk, and eating and bedtime come first as before.
