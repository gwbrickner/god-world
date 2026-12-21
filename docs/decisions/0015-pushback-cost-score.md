# 0015: Pushback on god orders uses a cost score

- **Date:** 2026-12-21
- **Decided by:** Graeson
- **Asked in:** issue #22

## Question

When a confirmed god order reaches a villager, what cheap rule (no LLM) decides whether they just do it, and when do they get an LLM `command` thought instead (comply, grudging, negotiate, refuse)?

## Decision

**Option A, a cost score.** Each villager compares what the order costs them (their needs, danger, their own plans) with how willing they are (trust, fear, traits). Below a threshold they comply without an LLM call. Above it they get an LLM `command` thought. Personality matters at the rule step, not only in the LLM step.

Option B (orders tagged easy, costly or dangerous in content) was rejected because it ignores personality until the LLM step.

## Follow-up

Lead proposes the concrete formula and starting numbers when phase 3 is planned. The numbers are placeholders Graeson can tune. Nothing in Phase 1 depends on this.
