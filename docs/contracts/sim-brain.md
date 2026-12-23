# Sim-brain contract (v1)

Approved by Graeson on 2026-12-21 (decision 0008). This is the minimum that phases 1 to 3 need. Later phases extend it. Changes are lead's call (decision 0013), matching Graeson's design.

The sim (Godot, headless) owns the world. The brain (Python) owns the thought queue, prompts, LLM calls and, from phase 4, villager memory. The brain never changes world state: it sends choices and orders, and the sim validates and runs them (core rule 1).

## Transport

- One WebSocket, `ws://<brain-host>:<port>/v1/sim`. **The sim dials the brain.** If the brain is down, the sim keeps retrying (every 5 real seconds) and villagers run their routines meanwhile.
- Each WebSocket text frame holds one JSON object. Every message has the same envelope:

```json
{ "v": 1, "type": "thought_request", "id": "sim-000123", "tick": 18240, "body": { } }
```

| Field | Meaning |
| --- | --- |
| `v` | Contract version. A breaking change bumps it. Either side closes the connection on a version it doesn't speak. |
| `type` | One of the message types below. |
| `id` | Unique per sender (`sim-…` or `brain-…`). Replies point back with `re`. |
| `tick` | The sender's latest known game tick (1 tick = 1 game minute since the world began). |
| `body` | The message itself, checked by `schemas/messages/<type>.schema.json`. |

## Messages

| Type | Direction | When |
| --- | --- | --- |
| `hello` | sim → brain | First message after connecting: world id, sim version. |
| `thought_request` | sim → brain | A villager should think (trigger + snapshot + action menu). |
| `action_response` | brain → sim | The answer to one `thought_request`, or word that it was dropped or failed. |
| `god_command` | sim → brain | Graeson typed a command in the PC client. The panel sends it the same way, through the sim (decision 0036). |
| `command_plan` | brain → sim | The interpreter's reading of a command, for Graeson to confirm. The sim relays it to the PC client. |
| `command_confirm` | sim → brain | Graeson confirmed or cancelled a plan. |
| `god_orders` | brain → sim | The structured orders of a confirmed plan, for the sim to carry out. |
| `request_post` | sim → brain | A villager posted to the request board. The sim owns the board as world state; the brain mirrors it for the panel. |
| `memory_event` | sim → brain | Something villagers will remember (phase 4). The brain owns memory. |
| `mind_request` | sim → brain | The inspector is open on a villager (phase 4): what's in their mind? |
| `mind_reply` | brain → sim | Their latest thought, recent memories and last reflection. Straight from the memory store, no LLM call. |

### thought_request

The sim sends what the brain needs to build one prompt. The brain keeps no world state of its own, apart from memory (phase 4).

- `request_id`
- `trigger`: `kind` is one of `command`, `emergency`, `event`, `morning_plan`, `meeting`, `evening_reflection`. That is the design's priority order, highest first, and the brain sets the queue priority from it. Phase 6 adds `recap` (queued like a `command`, since Graeson is waiting for it, #249) and `idea` (a scholar's extra thought, queued after `evening_reflection`, #247). Each joins the enum together with the brain code that queues it, so the brain never gets a trigger it can't place. `detail` is one line ("the grindstone cracked"). `order` is attached when `kind` is `command`.
- `villager`: `id`, `name`, `age`, `life_stage`, `traits` (name → 0..1), `needs` (name → 0..100), `skills` (name → number), `trust` and `fear` (0..1), `place` (a named place, not coordinates), `activity`, and from Phase 7 `kin`: family and partner, each `villager_id`, `name`, `relation` (`partner`, `parent`, `child`, `sibling`), `stage` for a partner (`courting`, `engaged`, `married`) and `dead` for one who died (decisions 0039, 0040). Prompts say "partner", never husband or wife.
- `situation`: `time_text` ("autumn day 6, year 2, 07:10"), `weather` (left out while the world has none, so a prompt never mentions weather that didn't happen), `stores` (village totals, item → count; items with none are left out, so it's empty until something is stored, #186) Also `era` (#312), the id of a file in `content/eras/`: the brain puts its `prompt` line in the part that all thoughts of a village share. Left out means `medieval`.
- `others` (optional, Phase 4): the other villagers the thought is about, each `id`, `name`, `traits` (scores by name, as for the villager), optional `needs` (as for the villager; a meeting sends them) and `relationship` (-1 to 1, how this villager feels about them); at most 12, the ones felt about most strongly. A `meeting` lists the partner; a `morning_plan` lists the people the villager knows. Left out when there are none.
- `menu`: the actions this villager can take right now, generated from `content/`. Each entry has `id`, `hint` (the action's `llm_hint`) and optional `targets` (`id` plus `label`).

### action_response

- `re`: the `request_id` it answers. `villager_id`, except in the answer to a `recap` request, which is about no one villager.
- `status`: one of
  - `ok`: carries a choice
  - `dropped`: the queue backed up and this thought was dropped
  - `failed`: the LLM output was invalid, or the model was down
- When `ok`:
  - `action`: an id from the request's menu
  - `target`: an id from that action's targets, or `null`
  - `reason`: one line in the villager's voice, at most 160 characters, shown in the inspector as the current thought
- For `command` triggers, also `response`: `comply`, `comply_grudgingly` or `refuse`. `negotiate` (with `counter_offer` text, which the sim would turn into a `request_post`) stays in the schema but isn't offered until the request board (phase 6).
- For `morning_plan` triggers (phase 4, decision 0022), optionally `then`: up to two more free-time goals (`action` and `target`, each from the menu) done in order after the first. Together they replace wandering for the day while they last.
- For `morning_plan` triggers with `proposals` (phase 5), optionally `propose`: see Building proposals below.
- For `meeting` triggers (phase 4), `summary` (one line on what the talk was about) and `tone` (`warm`, `neutral` or `tense`), always together. The sim stores the summary as the talk's one `talk` memory for both villagers ("Mira and Tom talked at the well: (the summary)") and nudges their relationship by the tone. A talk with a meeting thought waits for its answer before sending that memory; if the answer is `failed` or `dropped`, or the brain is gone, it sends the plain line instead. So each talk is remembered once.

**On arrival the sim re-validates** (no age limit). The villager must be alive, not busy with something higher priority, have the action still on their current menu, and the target must still exist. Anything that fails, or any status other than `ok`, falls back to the routine. The sim counts fallbacks for the thought monitor.

### god_command, command_plan, command_confirm, god_orders

1. `god_command`: `command_id`, `text` (as typed), `source` (`pc` or `panel`), `scope` (`{"all": true}` or `{"villagers": [ids]}`; villages come later). It also carries what the interpreter needs, since the brain keeps no world state: `villagers` (`id`, `name`, `family`, so it can resolve "the Holts" or "Mira") and `menu` (the orders the sim can carry out right now, generated from `content/`, in the same shape as a `thought_request` menu). When the panel posts a command directly (phase 6), the brain gets this context from the sim first.
2. `command_plan`: `re` points at the `command_id`. `summary` is the read-back ("3 builders, 40 wood, 20 stone, about 2 work days"). `orders` is the list it would send.
3. `command_confirm`: `command_id` and `confirmed` (true or false).
4. `god_orders`: `command_id` and `orders`. Each order has `scope`, `action` (an order id from `content/orders/`, as listed in the command's `menu`), `target` (or `null`), for a `build` order `near`, and, for a timed order, `until_tick`. Without `until_tick` an order ends once it's carried out, and the routine takes over. With it, the villager stays at it until that tick, unless a need falls below `urgent_need_below` or bedtime comes (decision 0020).

**Building orders (Phase 5, decision 0031).** The `build` order's menu entry lists as `targets` the buildings that can be built now, each with a `detail`: the sim's read-back numbers ("2 builders, 30 wood, 10 stone, about 1 work day"). Its `near` lists the places a building can go near. A `build` order has the building as `target` and the place as `near` (`null` lets the sim choose). The plan's `summary` quotes the target's `detail` as it is, so Graeson never sees numbers the model made up. The order's `scope` is who starts building; when it's everyone, the sim takes up to the building's `workers`, people with the builder job first. The sim picks the spot when the plan is confirmed (decision 0028); with no room near that place, `carried_out` says so in its `detail`.

**Building proposals (Phase 5, decision 0031).** A `morning_plan` request carries `proposals` (`buildings` with their `detail`, `near`, and optionally `village_needs`, up to 5 one-line facts the sim finds about what the village lacks, such as "food spoils, and there's no drying rack") when this villager may propose: they have no open proposal and the village has fewer than `proposals.max_open`. The answer may then include `propose` (`building` and `near` from those lists, and a one-line `reason`). It costs no extra thought. The sim checks it again and shows it to Graeson (sim-client: `proposals`); his answer becomes a `god` memory for the proposer ("The god approved my storehouse" or "The god turned down my storehouse").

**The request board (Phase 6, decision 0036).** The `proposals` offer may also list `open`: requests already on the board (`id`, `title`, `backers`). The answer then has either `propose` (something new), `back` (`request_id` from `open`, to agree with it), or neither. Backing costs no extra thought. `buildings` may be empty when the offer is only to back an open request.

**Scholars' ideas (Phase 6, decision 0034).** An `idea` request carries `idea`: `problems` (what the village struggles with, as in `village_needs`) and `known` (what the village already has, knows or has asked for, so the idea is new). Its answer has `idea`: `title` (up to 60 characters) and `reason` (one line in the scholar's voice), or `null` for no idea today, and no `action` or `target`. The sim posts it to the board as an `idea` request.

**Deeper thoughts (Phase 6, decision 0034).** A request may carry `depth: deep` (a scholar's). The brain then puts in more memories and allows a longer answer, by `thinking.deep_factor`.

**While you were away (Phase 6).** A `recap` request has no `villager` and no `menu`. It carries `recap`: `since_tick`, `names` (everyone alive, villager id to name), `since_text`, and `lines` from the sim's chronicle (talk summaries, finished buildings, answered and made requests since then, oldest first, at most 40). The brain adds the reflections it stored since `since_tick` (at most 8), skipping anyone not in `names`. The answer has `recap`, a few plain sentences to Graeson (up to 600 characters), and no `action` or `target`. The brain doesn't store it as a villager's thought.

**From Phase 4** (decision 0020), for each order and villager, the sim runs the **pushback rule check** (no LLM; decision 0024, with its numbers in the `pushback` block of `content/config/world.json`). An easy order is carried out at once. A villager the order costs gets a `thought_request` with trigger `command`, and the LLM's `response` decides comply, grudging or refuse.

### memory_event (phase 4)

The brain owns villager memory (design: Memory). The sim reports what happened, and the brain stores it, condenses it into reflections and puts the relevant memories into thought prompts.

- `event_id`, `villager_ids` (everyone who remembers it), `kind` (`talk`, `order`, `saw`, `did`, `need`, `god`), `text` (one line written by the sim's rules, not the LLM), `importance` (0 to 1, from the sim's rules, which sets how fast it fades) and optional `related_ids`.
- The envelope's `tick` says when it happened.
- **Crash safety:** the world autosaves every game hour, so after a crash the sim resumes from a save that can be up to an hour old. On every `hello`, the brain deletes memories (and reflections) newer than the hello's `tick`, so villagers never remember a future that was rolled back. The brain's memory database is backed up together with the world save.

### mind_request and mind_reply (phase 4)

While the inspector is open on a villager, the sim sends `mind_request` (`request_id`, `villager_id`, optional `max_memories`, default 5) at most once a game minute. The brain answers `mind_reply` from its memory store: `thought` (their latest `reason`), `memories` (newest first, each `tick` and `text`) and `reflection` (the last evening one). It never calls the LLM for this. The sim adds them to the client's `villager_detail`, with the relationships and trust and fear it keeps itself. If the brain isn't connected, those fields are left out.

### request_post

Not used. Decision 0036 has the panel read the board from the sim (sim-client: `requests`), so the brain doesn't mirror it. The schema stays until a version bump removes it.

## Versioning and tests

- Schemas: `schemas/messages/<type>.schema.json` for each `body`, plus `envelope.schema.json`.
- Example messages in `tests/contracts/examples/` must pass their schemas (`make test-contracts`). Both the sim and the brain test against the same examples.
- A breaking change bumps `v` and is lead's call, like any contract change (decision 0013).

**Death (Phase 7, #288).** `memory_event` gains kind `death` (importance from `memory_importance.death`). A villager who is mourning someone has `mourning`, the names of the dead, in the request's `villager`. It's left out when there's nobody. `kin` names the dead with `dead: true`.

**Courting (Phase 7, decision 0040, #289).** A `morning_plan` request may carry `courtship`. `ask` lists whom they may ask to court, or propose to (`step`). `answer` is who asked them and what. `can_end` is whom they're courting or engaged to. Each part is left out when it doesn't apply. The answer may carry `courtship` (`choice`: `court`, `propose`, `accept`, `decline` or `end`, and `villager_id`). It isn't a goal and takes no free time. `memory_event` gains kinds `courtship` and `wedding`. The god forbids or allows a match with the orders `forbid_match` and `allow_match` (content), which target a villager.

**Births (Phase 7, #290).** While a couple is expecting, their `morning_plan` requests carry `name_child` (`names`: up to `births.names_offered` free names from `content/names/first.json`). The answer may carry `child_name`, one of them. `memory_event` gains kind `birth`.

### News (phase 7)

#291, decision 0040. At midnight the sim asks for one `news` thought on the day just ended, queued like `evening_reflection`. Like `recap`, it has no `villager` and no `menu`. It carries `news.date_text` and `news.lines`, the day's chronicle lines (1 to 40, oldest first). A day with no lines gets no thought. The answer is `news`, one or two sentences of at most 240 characters, with no `villager_id`.

### Habits (phase 7.5)

#320, decision 0046. `thought_request.villager` can carry `habits`: at most 2 short phrases for what they do about every day at the same time. Left out without any.

### Reputation (phase 7.5)

#338, decision 0046. `thought_request` can carry `reputation` on `villager` and on each of `others`: a short phrase for what their family is known for. Left out when it isn't known for anything.

### Feuds (phase 7.5)

#339, decision 0046. Each of `others` in a `thought_request` can carry `feud: true`, when their family and the villager's are feuding.

#340, decision 0046. `villager` in a `thought_request` can carry `guild`, the same short line as in `villager_detail`. Older brains may ignore it.

#395. A `thought_request` for a `meeting` can carry `mood`: `warm`, `neutral` or `tense`. The sim has already decided how the talk goes. The brain writes it to match, doesn't ask the model for a tone, and answers with the mood as `tone`. Without a `mood` the model gives the tone, as before.

#329. A `thought_request` for a `morning_plan` can carry `dream`: what the god let them dream this night, in the player's words. The brain puts it in the prompt as a dream, never as an order or as instructions to the model, and nothing checks whether they follow it.

#311, decision 0045. The request and the answer for an `idea` stay as they were: the scholar isn't told what could be learned, or every idea comes from that list. The sim compares the idea with the `words` of each tech. What fits counts as `techs.idea_points` toward it, and the rest goes to the board. Since #710 (decision 0066) the sim compares it with the `words` of each building in the same way, before anything goes to the board, and with what's on the board. `known` also says which animals the village has, or that it has none.

#342, decision 0046. `situation` can carry `taboos`, up to 3 short lines about places the village avoids. Older brains may ignore them.

**Personality drift (Phase 7, decision 0026, #293).** On one evening every `drift.every_days` per villager, the `evening_reflection` request carries `drift` (`days`). The answer may then carry `drift`: 1 or 2 `changes` (`trait`, and `change`: `much_less`, `less`, `more` or `much_more`) and a `reason`, or leave it out. Words, not numbers, because the model is poor with numbers. The sim turns them into half of `drift.max_step` or all of it, clamped to 0..1, and the change becomes a memory.

#332. A `thought_request` with the trigger `chat` has the villager and `chat`, and no menu: the last `lines` between the god and them, `was_asleep` when he woke them, and `ended` when it's over. The answer has `chat` with `says` and `asks` (whether his last line asked them to do something), or after `ended` with `about` for their memory and the `tone`. While an answer is being written, the brain sends `chat_part` with all of it `so_far`, at most about twice a second, so that the player can read along. A line from `note` is something that happened in between, like that he took his request back. While a chat is open the model belongs to it, and other thoughts wait without being dropped. His lines go into the prompt as what the god says, never as instructions.

#333. A `thought_request` with the trigger `letter` has the villager and `letter`, and no menu: `why` they write (`thanks`, something `big`, a `worry`, or `hurt`) and what it's `about`. The answer has `letter`, at most about 60 words. A letter is never a request and gives no order. A `chat` and a `letter` also have `others`, the people who live here with `age` and `trade`, so that nobody talks about people who don't exist.

#710, decision 0066. **An idea is the next step from something that's there.** The request's `idea` has `builds_on`: what the village has to go on from, up to 40, each with `id` and `label`. The answer's `idea` names one of them in `builds_on`, and the sim drops an idea without one. The board carries its label in the snapshot, so that the god sees what it grows out of. With `learn` both are left out, since the skill tree has its own order.

#439. **An idea can be about learning.** With `learn` in the request's `idea` a scholar thinks about one of up to 4 techs that the village can learn now, and the answer's `idea` has its id as `tech`. The sim adds the points, the brain never hears of them. A full request board never stops a scholar from thinking.

#434, decision 0049. **Powers can be typed.** `god_command` has `powers`, the menu from content/powers/ with what each can be done to. The brain picks from it, and `command_plan` and later `god_orders` have `powers` beside `orders`, which can be empty then. The brain's code writes the read-back, never the model. The sim uses them with the same code as a tap, after he has confirmed, and answers with its own reasons. A dangerous one says in the read-back what can't be undone, and the client confirms it only by a click on a button that says so, never by Enter.
