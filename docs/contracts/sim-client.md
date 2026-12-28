# Sim-client contract (v1)

Written by lead on 2026-12-21 (decision 0014), to match Graeson's Phase 1 design (decision 0009): a PC client with a free camera and an inspector, linked to the sim by WebSocket and JSON snapshots. Phase 2 adds speed control (`set_speed`, decision 0016). Phase 3 adds the command box (`command`, `command_status`, `command_confirm`).

The sim owns the world. The client draws it. It can change the world's speed, and send commands for the villagers that the sim and brain then handle. It never changes world state and holds nothing that the sim doesn't send.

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
| `hello` | client → sim | First message after connecting: the client's version, and `kind` (`pc` or `panel`; left out means `pc`, decision 0036). |
| `welcome` | sim → client | The answer to `hello`: world id, sim version, current time, the snapshot rate cap. |
| `world_static` | sim → client | The parts that don't move (island size, places, who the villagers are). Sent right after `welcome`, and again whenever they change. |
| `snapshot` | sim → client | Where every villager is and what they're doing, after a tick. From Phase 5 also `stores`: what each store place holds (#186), and `projects` (decision 0031). From Phase 6 also `requests` (decision 0036). |
| `inspect` | client → sim | Graeson clicked a villager: ask for their details. |
| `villager_detail` | sim → client | The answer to one `inspect`. |
| `set_speed` | client → sim | Graeson changed the speed (phase 2). |
| `command` | client → sim | Graeson typed a command (phase 3). |
| `command_status` | sim → client | Where that command stands: thinking, planned (with the read-back), carried out, cancelled or failed. |
| `command_confirm` | client → sim | Graeson confirmed or cancelled the plan. |
| `request_answer` | client → sim | Graeson answered a request on the board: yes, no or build it (phase 6, decision 0036). |
| `recap` | sim → client | While you were away: a few sentences on what happened since the viewer last looked (phase 6). |

### Connecting

1. The client opens the socket and sends `hello`.
2. The sim answers `welcome`, then `world_static`, then the current `snapshot`.
3. From then on the sim sends a `snapshot` after each tick, at most `max_snapshots_per_second` a second (4 for now). When ticks run faster than that (`--run-ticks`, catch-up), only the newest snapshot goes out.

A client that sends anything before `hello`, or a message that fails its schema, is disconnected. The sim logs it, and the world goes on.

### Positions and smooth movement

Positions are in metres on the island's ground plane (`x`, `z`, Godot's axes, Y up). The well is at 0,0. At normal speed a tick lasts 5 real seconds, so the client blends each villager between the last two snapshots it got. It therefore shows the world about one tick behind, and walking looks smooth without extra traffic. When a snapshot isn't 1 or 2 ticks after the one before it (a load, a catch-up, or time going backward), the client snaps everyone to their new spots instead of sliding. Distance can't be the test, because villagers walk `walk_speed` metres a tick (15 from Phase 5, 60 before), so a walk can cover most of the island in a tick or two (measured on #21 at 60: 232 of 258 moves over 10 m). Snapshots carry only end points, so a villager sliding past a building can cut its corner. That's accepted for now.

### snapshot

Each villager, every time: `id`, `x`, `z`, `place` (the place they're at, or `null` on the way somewhere), `activity` (a short line for a label, such as "sleeping" or "walking to the food store"), and `needs` (every need, 0 to 100). From Phase 5 also `job`, the label of their job (#198), left out for children and elders; `villager_detail` has it too. `villager_detail` also has `tool`, the uses left on the tool they work with (#203), left out when they have none. With 30 villagers this is about 6 KB a snapshot.

### Buildings (phase 5)

Decision 0031. A snapshot carries `projects`, the buildings going up: `id`, `building`, `label`, `x`, `z`, `w`, `d` (the footprint, in metres), `stage` and `stage_label`, `progress` (0 to 1, of the whole building), `missing` (materials still to come from the stores, left out when none) and `builders`. When one is done it becomes a place. The sim sends `world_static` again to every client, and the new place has `building`, `w` and `d`, so the client can draw it (a box until phase 9).

Both `projects` and `requests` are left out when empty. A snapshot also carries `resources`: what's left at each place whose resource has an `amount` (place id → count), so a client can show a spot running out and growing back.

### The request board (phase 6)

Decision 0036. A snapshot carries `requests`, the board: every open or being-made request, of any kind. Each has `id`, `kind` (`building` or `idea`), `title`, `reason` (in the first asker's voice), `askers` (who asked first, then who backed it, each `villager_id` and `name`; the count is how many agree), and `status` (`open` or `being_made`). Building requests also have `building`, `near` and `near_label`, and `detail` (the read-back numbers). `can_grant` says whether yes is possible right now. Idea requests have `issue_text`, the body for the build-it GitHub issue (who asked, why, the village, the era).

The client answers with `request_answer` (`request_id`, `answer`: `yes`, `no` or `build_it`). Yes is only for a request whose `can_grant` is true: a building becomes a project, as if Graeson had ordered it; builders work on it during work hours. Build it is for what the game doesn't have yet. The request turns `being_made`, and the panel opens a prefilled GitHub new-issue page with the `villager-request` label and `issue_text`. The sim never talks to GitHub. Everyone who asked or backed it gets a `god` memory of the answer. An answer to a request that's gone, or a yes that can't be granted, is ignored, and the next snapshot shows how things stand.

Phase 5's `proposals` and `proposal_answer` were replaced by `requests` and `request_answer` (#278).

### While you were away (phase 6)

A `hello` may carry `last_seen_tick`. If more than 6 game hours have passed since then, the sim asks the brain for a `recap` thought (sim-brain) and, when it comes, sends `recap` (`since_tick`, `text`, at most 600 characters) to that client only. With no brain, or a failed thought, there's no recap. A viewer keeps its own `last_seen_tick`; the panel stores it in the browser.

### inspect and villager_detail

The inspector asks only when Graeson opens it, and again each game minute while it stays open. The answer echoes the request's `id` in `re`. An unknown or departed villager comes back `found: false`, with no `villager`. The details are the snapshot fields plus `name`, `family`, `house`, `age` (in game years) and `traits` (0 to 1). From phase 4 it can also carry `thought`, `memories` (newest first), `reflection`, `relationships` (each `villager_id` and a `score` from -1, rival, to 1, close friend) and `trust` and `fear` (0 to 1). Mind fields come from the brain and are left out while it's down. From Phase 7 also `kin`, as in sim-brain.md: family and partner, with the partner's `stage` and `dead` for those who died. Both a snapshot's villagers and the details carry `health` while someone isn't well: `ill` before dying of old age (#287), `starving` when sick from hunger (#288). It's left out while they're well.

### Speed (phase 2)

`welcome` and every `snapshot` carry `speed`: `mode` (`idle`, `normal` or `fast`) and `until_tick` (the tick a fast-forward target ends at, or `null`), and optionally `until_text`, the same tick as a game date written by the sim like `time_text` (or `null`). The client knows no calendar, so it shows this. Decision 0016 sets the rules:

- `set_speed` with `mode: fast` and no `until` is a toggle that stays on until a `set_speed` with `mode: normal`.
- `until` can be `{"next": "morning"}` (06:00), `{"next": "season"}`, or `{"days": N}` (1 to 40). The sim works out `until_tick` and returns to normal when it gets there.
- A client can't ask for idle. The world goes idle on its own when the last client disconnects, and that cancels any fast-forward. The first client to connect brings it back to normal. Clients whose `hello` says `kind: "watcher"` (programs such as the phone-alert watcher, #294) don't count: with only watchers connected the world goes idle, and a watcher connecting doesn't wake it.
- With several clients connected, the last `set_speed` wins. Everyone sees the change in the next snapshot.

### Commands (phase 3)

The client never talks to the brain. The sim relays (docs/contracts/sim-brain.md, god_command):

1. The client sends `command` (`text`, `scope`). The sim gives it a `command_id`, answers `command_status: thinking`, and sends the brain a `god_command` with the villagers and the order menu.
2. When the brain's `command_plan` arrives, the sim sends `command_status: planned` with the `summary` read-back ("All 8 villagers walk to the well").
3. The client shows it with confirm and cancel. `command_confirm` goes to the sim, which forwards it to the brain.
4. When the orders have been handed out, the sim sends `carried_out`. If some villagers have to think about their order first (pushback, decision 0024), it sends `thinking` again and waits until all of them have decided; then `carried_out` has the plan's `summary` and a `detail` naming who refused and who went grudgingly ("Tom refused. Ana and Mira went grudgingly."). A lost brain or a newer order ends the wait. A cancel gives `cancelled`, and is ignored once the plan is no longer `planned`.
5. Anything that goes wrong (the brain isn't connected, the interpreter couldn't read it, a plan with nothing the sim can do) gives `failed`, with a one-line `detail` for Graeson.

Every connected client gets the `command_status` messages, so a second window shows the same plan. A client that connects while a command is still `thinking` or `planned` gets that command's latest `command_status` right after `welcome`, so it can confirm or cancel it too. When a plan was handed out but some orders were dropped, `carried_out` has a `detail` saying what didn't work.

## Versioning

Adding an optional field isn't a breaking change. Removing or renaming a field, or changing what one means, bumps `v`. The client and the sim are built from one Godot project and ship together, so a mismatch shows up only with an old client against a new server, which then gets a clear "update your client" close reason.

### Death (phase 7)

#288. A villager who dies leaves the snapshots. The sim sends `graves` after `world_static`, and again with the whole list whenever a grave is added: `id`, `name`, `age`, `tick`, `cause` (`old_age` or `hunger`), `x`, `z`. Graves aren't places, and people walk past them. When everyone has died, snapshots carry `village_empty: true` and no villagers. A villager sick from hunger puts up a request of kind `help` ("food for Jory"), and so does the family of an elder who is ill from old age ("care for Hanne", decision 0041). It can only be answered `no` (`can_grant` is false), and it closes by itself once they eat or die. Helping is a command: food for the hungry, and `care_for` for an ill elder, who then recovers with a chance of `ageing.recover_chance`.

### Households and births (phase 7)

#290. A snapshot carries `houses`: each place people live in, with its `beds` and `residents`. A villager with a child on the way carries `expecting` (`partner`, `due_tick`) in snapshots and details.

### Fields (phase 7)

#300, decision 0042. A snapshot carries `fields`: each field's `place` and `state` (`empty`, `planted`, `growing` or `ripe`), and `left` (food still to bring in) while it's ripe.

### Building on their own (phase 7)

#302, decision 0043. A project the villagers started themselves carries `self_started: true`. The god can cancel one (order `cancel_building`, whose target is a `project`), and turn self-building off or on (`stop_self_building`, `allow_self_building`).

### Trades (phase 7)

#303, decision 0043. `villager_detail` carries `trade` (the label of the trade they keep) and `practice` (0 to 1, 1 = mastered). Both are left out for those without a trade.

### History and news (phase 7)

#291, decision 0040. Two messages, each sent once after `world_static` with everything there is, and after that with only the new entries, which the client adds to what it has. A `welcome` starts both over.

- `history`: the village's permanent history, oldest first. Each entry has `tick`, `date`, `kind` (`birth`, `wedding`, `death`, `first` for the first finished building of a kind, `made` for a request built through build it), `text` and `villager_ids` (who it's about, who may be dead by now).
- `news`: the daily news, the last 7 days at first. Each entry has `tick`, `date` and `text`.

### Families (phase 7)

#292. `families` lists everyone who ever lived in the world, for the panel's cards and family tree. It's sent after `world_static`, and again with the whole list whenever it changes: a birth, a death, a new stage or a birthday. The living come first in snapshot order, then the dead oldest first. Each person has `id`, `name`, `family`, `age` (whole years; at death for the dead), `parents` (0 to 2 ids, who may be dead), `partner` (`{villager_id, stage}` or null; for the dead, the one they had when they died) and, for the dead only, `died` (`tick`, `date`, `cause`). Children aren't listed: they're the people who name this one as a parent.

### Techs (phase 8)

#310, decision 0045. `techs` is sent after `world_static`, and again whenever it changes, at most once a game hour. `known` lists the techs the village knows in the order learned (`id`, `label`, `line`, `tick`). `learnable` lists the techs whose `requires` are all known, with `progress` (0 up to `cost`). A learned tech also adds a `history` entry of kind `tech`.

### Injured (phase 7.5)

#316, decision 0046. `health` in `snapshot` and `villager_detail` can be `injured`: hurt at work and resting at home for a few days.

### Sick (phase 7.5)

#317, decision 0046. `health` can be `sick`: ordinary sickness that passes in a few days and can spread. `ill` stays the elders' last illness. `sickness` is a new cause of death in `families` and `graves`, for people who were already starving or in their last illness.

### Habits (phase 7.5)

#320, decision 0046. `villager_detail` can carry `habits`: at most 2 short phrases for what they do about every day at the same time. Left out without any.

### Reputation (phase 7.5)

#338, decision 0046. `villager_detail` can carry `reputation`: a short phrase for what their family is known for. Left out when it isn't known for anything.

### Feuds (phase 7.5)

#339, decision 0046. `villager_detail` can carry `feuds`, the families theirs is feuding with, and `history` has the kind `feud` for when one begins or ends.

#340, decision 0046. `villager_detail` can carry `guild`, one short line about their guild and whether they're its master, and `history` has the kind `guild` for when one forms, gets a new master or ends.

#380, decision 0053. `happenings` tells a client what just happened, with its `kind` (a file in `content/happenings/`), `text`, who it's about, where, and the `cause`: `god`, `nature`, `unknown` or a villager's id. It comes with the next snapshot, is never repeated, and may be ignored. `history` comes in parts of at most 500 entries, the newest part first and each part oldest first. A part with `older` goes in front of what the client has, and `more` says that another follows.

#382, #444, decision 0053. How people look and move. In a snapshot, a villager can have `doing` (one fixed word for the movement), `gesture` (a short one on top), `carrying` (an item id), `inside` (don't draw them) and `trade` (their job's id, for clothes). `world_static` has `looks`: `skin`, `hair` and `body`, and is sent again when someone's body changes. `activity` and `job` stay for reading only: no picture may depend on them. Places and projects have a `look`, a number that picks one of their kind's models and stays with them. Gathering places have the `amount` they hold when full, and projects their `cost` and what's `delivered`. With empty hands, `walk_cane`, `limp`, `walk_tired` and `walk_grumpy` can stand for `walk`. A snapshot has `minute_of_day` (0 to 1439) for the light. And `season`, `season_day` and `year`, for the light and the plants.

#312, decision 0045. `world_static` and every snapshot carry `era` (`id` and `label`). While a new era is celebrated, a snapshot has `festival` with its `until_tick`.

#313. `techs` can say which are `key` techs of the era, what each one `unlocks` (short lines for reading), a `line` for the learnable ones too, and in `key` how many of the era's key techs are known.

#344, decision 0046. A snapshot can carry `weather`: its `kind` (`clear`, `cloudy`, `rain`, `storm`, `snow` or `drought`), the `temperature` in whole degrees Celsius, and `coming: storm` when one is less than a day away.

#381, decision 0053. `ground` is the grid under the island: `size` by `size` cells of `cell` metres, row by row from the corner with the smallest x and z, with `heights` in centimetres, how `trodden` each cell is (0 to 255) and which are `water`. All of it comes once after `world_static`. After that, at most once a game day, only `changed`: `[cell, height, trodden, is it water]` for each cell that changed enough to see. Positions stay flat: a client lifts what it draws to the height there.

#345, decision 0046. A flood shows as `is water` in `ground`: the cells that went under, and later the ones that are dry again.

#342, decision 0046. A place in `world_static` can have `lines`, each with a `date` and a `text`: what the village wrote on its monument.

#343, decision 0046. A snapshot has `tide: low` while the sea is out extra far. `villager_detail` can carry `treasures`, strange things from the beach that they keep.

#346, decisions 0046 and 0050. A snapshot has `pens`: how many `sheep` and `chicken` are in each, how good its `fence` is (0 to 1), and `loose` for the ones in a field.

#347, decision 0046. A snapshot can carry `animals`, the dogs and geese that walk about (`id`, `kind`, `x`, `z`, and for a dog its `name` and the `owner` it follows), and `cats`, how many live at each store. They move about once a game hour, so a client slides them there.

#348, decision 0046. `villager_detail` can carry `belongings`, up to 8 short lines about what's theirs, and each of a snapshot's `houses` the `food` kept there.

#349, decision 0046. `villager_detail` can carry `debts`, up to 5 short lines, and `wealth`: `poor`, `modest`, `comfortable` or `rich`, their household compared with the village's middle one.

#350, decision 0046. A snapshot can carry `water`: the `level` of the groundwater (0 to 1), and `low` while the wells run low.

#326, decisions 0048 and 0049. `world_static` lists the god's `powers` for the menus. A client uses one with `use_power`: its `power`, and `at` (a spot) or `target` (a villager or place) if it `needs` one, and for gifts a `count`. A power that needs a place can say which kind with `on`: `field` or `site`, so that menus only offer those. The sim checks it either way. The sim answers that client with `power_result`: `done`, and a `text` that says what happened or why it couldn't. A `dangerous` one is asked about once more by the client. `gifts` in a snapshot are the ones still lying about.

#326, decisions 0048 and 0049. `world_static` lists the god's `powers` for the menus. A client uses one with `use_power`: its `power`, and `at` (a spot) or `target` (a villager or place) if it `needs` one, and for gifts a `count`. The sim answers that client with `power_result`: `done`, and a `text` that says what happened or why it couldn't. A `dangerous` one is asked about once more by the client. `gifts` in a snapshot are the ones still lying about. A field or a building site that's blessed right now has `blessed` there, so that clients can show it as long as it lasts.

#327. A snapshot can have `village_says`: up to 3 short lines on how the village sees its god, such as that people wait for gifts, or that one family gets more than the others.

#329. A power in `world_static` can have `asks`: `text`, `hour` or both, which the client asks for and sends in `use_power`. While an omen is in the sky, a snapshot has `omen` with its `until_tick`. `dreaming` has the ids of those who are asleep and dreaming what the god sent them, so that clients can show it over their roof.

#330, decision 0058. A power with a `step` (1 to 5) is a punishment. `villager_detail` has `punished` for whoever had one lately: the highest `step`, and `until_tick`, when it's forgotten. A villager in a snapshot has the step alone, as `punished`. Clients offer step 5 only for somebody who's at 4, and the sim checks it either way. `struck` is the cause of death of the last step.

#331. After a power that changes the land, the sim sends the changed cells as `ground` at once and as they change, and not only at the end of the day. A cell that's water inland is a stream. A forest he planted is a place like the others. A power for a spot can have `reach` in `world_static`: how far around the spot it goes, in metres, so that the ring shows it.

#532. A villager in a snapshot can have `beside`: who's near and matters most to them, as `friend`, `couple`, `rival` or `comforts`. The sim picks one, a mourner first, then a partner, a rival and a friend, so that clients only show it. `mourns` is there while they mourn, and `feels` (`trust` or `fear`) for those who feel a lot of it, for how they look up when the god does something near.

#341, decision 0046. Each of a snapshot's `houses` can say whether its `hearth` and its `lamp` are lit. The client draws chimney smoke and lit windows from them.

#332. **A chat with one villager.** A client sends `chat` with `do`: `start`, `say` with a `text`, or `end`. The sim sends `chat_state` to all clients after each change: the `lines` so far, `is_thinking` while an answer is on its way, `so_far` with what's written of it already, and `ended` with the reason when it's over or couldn't begin. There's one chat at a time. When a line of his sounded like a request, it has `asks`, and a `command_status` with the read-back follows as for a typed command. What a villager says never does anything by itself.

#541. `streams` in `ground` says which water is a stream that stays. The rest is a flood.

#333. **Letters.** After connecting a client gets `letters` with all that are kept, and later each one that's new or has changed. `letter_answer` says that he has read one, or carries one line back, which they remember. `chat` with `do` `start` can have a `letter_id`: then the letter is their first line in the talk.

#470. **Big days.** A snapshot has `wedding` from the hour before until it's over, `funeral` while people stand at the grave, and `lantern_boats` on the evening after a funeral: whoever was there kneels at the shore (`doing` `watch_boats`) and sets a boat down (`gesture` `let_go`). It's there from when they set off, half an hour before the first boat, so that everybody finds their place. The app works out where each boat is from the minutes since `since_tick`, also when it was closed in between. No boats in a storm: then it's the next evening.

#533. **The handed-down cloak.** A villager in a snapshot has `cloak` while they wear one that was handed down: on cold days only. `patches` has a family for each generation. `graves` has the `trade` and the `partner` of whoever died, for their stars. `families` has a number for each family, for good, and the colour of a family goes by it. `snapshot` has `farewell` while somebody old is about to die, so the app can show how they go. `news` has `today`: what the chronicle has had since midnight, as the whole list each time, so a client shows it above the last day's news.

#535, decision 0060. **Homes change one by one.** A place has the `era` in whose way it was built, and keeps it when the village enters the next one. While a family rebuilds its home, `houses` has `rebuilding` with what it becomes and how far they are, and after that `world_static` has the new `era` and `building`. An empty house that falls apart has `decay`.

#445. A place that somebody built has `since`, the tick when it was built or last rebuilt, so a client can let it grow old. An empty home has `decay` in `houses` (#535).

#727, decision 0068. **What grows and lies on the island** comes in `wilds`: after `world_static` the `kinds` and all `things`, and then what's new, different or `gone`, with the first snapshot after it. A thing isn't a place: it has a number, a kind, a spot, a size and what's left of it. The app draws it, lets a tree fall when it's `felled`, and shows a name only with the mouse on it. **Big deposits** (the quarry, the ore, the clay) stay places. With `build_here` the god has a building put on one, and `build_result` says whether they will. Which buildings can stand there is in the content (`on_node`), and one that needs a skill they don't have says so in the result. A tree that's `felled` leaves other things on its spot: logs that get fewer as they're carried home, and a stump. So whoever connects later sees them, too.
