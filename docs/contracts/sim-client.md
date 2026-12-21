# Sim-client contract (v1)

Written by lead on 2026-12-21 (decision 0014), to match Graeson's Phase 1 design (decision 0009): a watch-only PC client with a free camera and an inspector, linked to the sim by WebSocket and JSON snapshots. Commands from the client come in phase 3 and will extend this contract.

The sim owns the world. The client only draws it: it never changes world state and holds nothing that the sim doesn't send.

## Transport

- One WebSocket, `ws://<sim-host>:<port>/v1/client`. **The client dials the sim.** If the sim is down, the client shows "connecting…" and retries every 5 real seconds.
- The sim serves any number of clients at once. A slow client never slows the world down: if a client falls behind, the sim drops old snapshots for it and sends only the newest one.
- Each WebSocket text frame holds one JSON object, in the same envelope as the sim-brain contract:

```json
{ "v": 1, "type": "snapshot", "id": "sim-000401", "tick": 1442, "body": { } }
```

| Field | Meaning |
| --- | --- |
| `v` | Contract version. A breaking change bumps it. Either side closes the connection on a version it doesn't speak. |
| `type` | One of the message types below. |
| `id` | Unique per sender (`sim-…` or `client-…`). Replies point back with `re`. |
| `tick` | The sender's latest known game tick. The client sends the tick of the last snapshot it drew (0 before the first). |
| `body` | The message itself, checked by `schemas/messages/client/<type>.schema.json`. |

## Messages

| Type | Direction | When |
| --- | --- | --- |
| `hello` | client → sim | First message after connecting: the client's version. |
| `welcome` | sim → client | The answer to `hello`: world id, sim version, current time, the snapshot rate cap. |
| `world_static` | sim → client | The parts that don't move (island size, places, who the villagers are). Sent right after `welcome`, and again whenever they change. |
| `snapshot` | sim → client | Where every villager is and what they're doing, after a tick. |
| `inspect` | client → sim | Graeson clicked a villager: ask for their details. |
| `villager_detail` | sim → client | The answer to one `inspect`. |

### Connecting

1. The client opens the socket and sends `hello`.
2. The sim answers `welcome`, then `world_static`, then the current `snapshot`.
3. From then on the sim sends a `snapshot` after each tick, at most `max_snapshots_per_second` a second (4 for now). When ticks run faster than that (`--run-ticks`, catch-up), only the newest snapshot goes out.

A client that sends anything before `hello`, or a message that fails its schema, is disconnected. The sim logs it, and the world goes on.

### Positions and smooth movement

Positions are in metres on the island's ground plane (`x`, `z`, Godot's axes, Y up). The well is at 0,0. At normal speed a tick lasts 5 real seconds, so the client blends each villager between the last two snapshots it got. It therefore shows the world about one tick behind, and walking looks smooth without extra traffic. When a villager's position jumps by more than 10 m between two snapshots (a load or a catch-up, say), the client snaps them there instead of sliding.

### snapshot

Each villager, every time: `id`, `x`, `z`, `place` (the place they're at, or `null` on the way somewhere), `activity` (a short line for a label, such as "sleeping" or "walking to the food store"), and `needs` (every need, 0 to 100). With 30 villagers this is about 6 KB a snapshot.

### inspect and villager_detail

The inspector asks only when Graeson opens it, and again each game minute while it stays open. The answer echoes the request's `id` in `re`. An unknown or departed villager comes back `found: false`, with no `villager`. The details are the snapshot fields plus `name`, `family`, `house`, `age` (in game years) and `traits` (0 to 1). Later phases add memories and relationships here.

## Versioning

Adding an optional field isn't a breaking change. Removing or renaming a field, or changing what one means, bumps `v`. The client and the sim are built from one Godot project and ship together, so a mismatch shows up only with an old client against a new server, which then gets a clear "update your client" close reason.
