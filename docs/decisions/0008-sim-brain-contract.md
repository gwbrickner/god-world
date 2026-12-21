# 0008: Sim-brain contract v1

- **Date:** 2026-12-21
- **Decided by:** Graeson
- **Asked in:** live session (Phase 0 kickoff, step 7)

## Question

How the sim and the brain talk, and what they send, for phases 1 to 3.

## Options

- Transport: **one WebSocket, the sim dials the brain** / HTTP plus polling / WebSocket with the brain dialing the sim.
- Late replies: **re-validate on arrival, no age limit** / re-validate plus a max age.
- Commands: **both entry points (PC via sim, panel direct) go to the brain's interpreter, and confirmed orders go to the sim** / everything through the sim / everything through the brain.
- Pushback: defer it (obey in phase 3) / an LLM thought for every targeted villager / **a cheap rule check, with an LLM thought only for villagers the order costs**.

## Decision

The options in bold, and the draft approved as written: `docs/contracts/sim-brain.md`, `schemas/messages/`, `tests/contracts/`.

Still open: the pushback rule check's formula and numbers. It will get its own `question` issue, and nothing that depends on it gets marked `ready`.

## Amended

2026-12-21 (lead, decision 0013): `god_command` gained required `villagers` and `menu` so the interpreter can read a command without world state of its own. Nothing was built against `god_command` yet, so `v` stays 1.
