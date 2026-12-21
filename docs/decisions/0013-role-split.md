# 0013: Graeson makes game-design calls; lead makes the rest and directs builder

- **Date:** 2026-12-21
- **Decided by:** Graeson
- **Asked in:** live session

## Question

Who makes which decisions. Until now, rule zero sent every non-code decision to Graeson: contracts, schemas, dependencies, tools, folder structure.

## Decision

Graeson wants to stay high-level:

- **Graeson** makes the game-design decisions: play, look and feel, scope and priorities, gameplay numbers he wants to set, and big one-way or costly choices (the model, hardware, money, the live world).
- **Lead** makes every other decision (contracts, schemas, save format, dependencies, tools, CI, process, placeholder numbers, issue breakdown), records each in `docs/decisions/`, and fully directs builder.
- **Builder** asks lead (an `@lead:` comment on its issue), not Graeson.
- Lead checks on builder's work regularly, so it can't drift far before it's corrected.

CLAUDE.md (rule zero, who's who, workflow) and the design doc's agent rules 1 and 6 were updated to match.
