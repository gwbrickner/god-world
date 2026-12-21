# 0024: The pushback cost score, with placeholder numbers

- **Date:** 2026-12-21
- **Decided by:** lead (decision 0015 left the formula and numbers to lead; Graeson can tune any of them)
- **For:** Phase 4 (decisions 0020, 0022)

## The rule (no LLM)

For each villager an order reaches, the sim works out a **cost** and a **willingness**, both 0 to 1:

**cost** = the smaller of 1 and the sum of (corrected 2026-12-21: the first version said "larger", a typo found in #171):

| Part | Value |
| --- | --- |
| Interrupts eating or talking | 0.3 |
| Interrupts sleep (bedtime) | 0.6 |
| A need they'd have to ignore (timed orders only): for the lowest active need, `(act_below - value) / act_below`, if above 0 | × 0.5 |
| The trip: path length / island diameter | × 0.2 |
| Replaces a goal from their morning plan | 0.1 |
| Danger | 0 until orders carry a danger value (later phases) |

**willingness** = 0.5 × trust + 0.3 × fear + 0.2 × (driven + kind) / 2

- **cost ≤ 0.6 × willingness:** they just do it, with no LLM call.
- **Otherwise:** a `command` thought. The LLM picks `comply`, `comply_grudgingly` or `refuse` (`negotiate` waits for the request board, phase 6, so it isn't offered yet).

## Effects

| Outcome | Trust | Other |
| --- | --- | --- |
| Done without a thought | +0.01 | none |
| `comply` after a thought | +0.01 | none |
| `comply_grudgingly` | −0.02 | walks at 80% speed, and remembers it (importance 0.5) |
| `refuse` | −0.03 | doesn't do it, and remembers it (importance 0.7) |

Fear doesn't move until punishments exist (decision 0022). Starting values: trust 0.5, fear 0.2.

## Where the numbers live

All of these go into `content/config/world.json` (a `pushback` block) when Phase 4 is built, so they can be tuned without code. These are guesses meant to make roughly 1 order in 5 cost someone something. The Phase 4 playtest will tell.

## How #171 read it (lead agreed)

- Going home at bedtime doesn't count as interrupting sleep.
- "Replaces a goal from their morning plan" counts only while they're busy with their plan.
- `carry_on` never costs anything.
