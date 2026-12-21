# 0033: one villager a morning may ask for a building

**Decided by:** lead, 2026-12-21 (a placeholder number; Graeson can tune it)

## Context

Real runs on #229: once the morning plan's answer always has a `propose` field (with `null` for no), 8 of 8 villagers asked for a building on the same morning. With the field optional, 0 of 8 did. Every villager asking every morning would keep the request queue full (`max_open` 3) almost all the time, and each plan would be slower (28 s against 23 s) and longer.

## Decision

- `proposals.offers_per_day` in `content/config/world.json` (placeholder: **1**) says how many villagers' morning plans include the offer each game day.
- The sim takes villagers in turn, so a different one each morning. Only adults who can work get the offer.
- No offer goes out while `max_open` proposals are already waiting, or when the facts list (`village_needs`) is empty.
- The model still decides; a `null` answer means no request.

So Graeson gets at most one new request a day, and the other plans stay short and fast.

## Open

How often he wants to be asked is his to tune. If he says it's too often or too rare, change the number; no code change needed.
