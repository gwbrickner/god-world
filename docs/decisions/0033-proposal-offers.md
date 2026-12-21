# 0033: one villager a morning may ask for a building

**Decided by:** lead, 2026-12-21; the numbers set by Graeson the same day (3 a morning, 8 open at most)

## Context

Real runs on #229: once the morning plan's answer always has a `propose` field (with `null` for no), 8 of 8 villagers asked for a building on the same morning. With the field optional, 0 of 8 did. Every villager asking every morning would keep the request queue full (`max_open` 3) almost all the time, and each plan would be slower (28 s against 23 s) and longer.

## Decision

- `proposals.offers_per_day` in `content/config/world.json` (Graeson's pick: **3**) says how many villagers' morning plans include the offer each game day.
- The sim takes villagers in turn, so a different one each morning. Only adults who can work get the offer.
- No offer goes out while `max_open` proposals are already waiting, or when the facts list (`village_needs`) is empty.
- The model still decides; a `null` answer means no request.

`proposals.max_open` is now **8** (Graeson's pick; it was 3 in decision 0031). So Graeson gets at most 3 new requests a day, with up to 8 waiting, and the other plans stay short and fast.

## Open

Graeson, asked live: "i think that for requests if they like imagine something they should be able to ask for it, maybe i should up the amount of requests", then "3 a morning" and "maybe like 8 requests max?". Asking for things that aren't in the game yet is the Phase 6 request board (design: Request board, inventions). Both numbers are his to tune; no code change needed.

## One request per building

A building that's already asked for, or going up, isn't offered to anyone else, so only one request per building is open at a time. With 4 buildings in Phase 5, that's at most 4 open, so `max_open` 8 only starts to matter as buildings are added. That's on purpose: in the real run 7 of 8 villagers asked for a drying rack, and 7 copies of it would only clutter the list. When the Phase 6 request board comes, several villagers asking for the same thing show as one request with a count ("petitions with support", decision 0026).
