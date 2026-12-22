# How the systems fit together: an inventory

Read on 2026-12-22: main at `45ff8f0` ("docs: how models fit the game", #376), plus the unmerged branches (each checked out in its own worktree, read only): `289-courting` 1163149, `290-births` aae6d60, `291-news` c2eca25, `292-panel-families` 8154d0a, `293-drift` a8185f2, `294-alerts` 6b29460, `295-phase7-check` fde7e4c, `300-fields` ca7c210, `302-self-build` 289f28f, `303-trades` 2b47471, `309-medieval-techs` c25423e, `310-learning-techs` b6ccfc6, `316-tiredness-accidents` fc5fb6b, `317-sickness` be50ba1, `318-overuse-and-seed` 980ce09, `319-rats` a9b7492, `320-evenings-habits` e5fee2e, `338-reputation` df503a4, `339-feuds` daebe4c (this one holds everything from 289 to 339 stacked, so "on 339" means "in that stack"), `353-plain-talk` 177d792, `354-talk-topics` 239a648, `370-pc-lives` eb1ec01, and for two extra items `248-personality` bbfb189 and `254-recap-card` 68fb9a9. Also read: `docs/design.md`, all 52 files in `docs/decisions/`, `docs/contracts/`, `schemas/`, `content/`, `sim/`, `brain/`, `panel/`, `sim/client/`, `infra/`, and the open issues downloaded with comments (69 issues).

How to read the "State" column: **merged** = on main at the commit above. **branch N** = built on that branch, not on main. **issue #N** = only an issue exists (nothing in the code). **design only** = only `docs/design.md` or a decision says it. Where a branch says "stack", the code is in the 339 worktree. "Thoughts?" means LLM calls: "No" = rules only.

Source style: file path (and line or section), `#N` = issue (the file under `inv/`), `0NNN` = decision number in `docs/decisions/`.

---

## 1. Systems

### 1a. Time, speed, detail levels

| System | What it does | State | Reads from | Changes | Carried by | Thoughts? | Source |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Tick clock and calendar | 1 tick = 1 game minute; 4 seasons x 10 days; the world's `step()` runs the same rules every tick | merged | `content/config/world.json` | `world.tick`, season/day/year | `time_text` in every snapshot; `tick` in every envelope | No | `sim/world.gd:200` (step), `sim/calendar.gd`, design "Time and simulation" |
| Speed modes | idle (15 s per tick), normal (5 s), fast (0.8 s); idle when the last client leaves; fast-forward until morning/season/N days | merged | client count, `set_speed` | only how often ticks run | `set_speed` (client to sim); `speed` in `welcome` and `snapshot` | No | `sim/speed.gd`, `content/config/world.json` (`seconds_per_tick`), decision 0016, `docs/contracts/sim-client.md` "Speed" |
| Watcher clients don't count as watching | a client that says `hello` with `kind: watcher` doesn't wake the world or get a recap | branch 294 (in the 339 stack) | `hello.kind` | world speed | `hello` kind `watcher` | No | `sim/client_server.gd:56,224` in wt339; `docs/contracts/sim-client.md` (wt339) "Speed" |
| Light detail level | when nobody watches, walkers aren't moved until they arrive; "everything still happens on the same tick" | merged | `is_light` | villager positions only | not sent | No | `sim/world.gd` (`set_light`), decision 0016 |
| Abstract detail level and time skip | whole days computed as summaries, years jump in seconds; the AI writes a chronicle afterwards | design only (Phase 10 has only a Status issue, #92; its place is "decided later") | n/a | n/a | n/a | design says one chronicle call | design "Detail levels", design phase 10, decision 0048 ("Phase 10, Time skip, isn't needed for going live"), #92 |
| Fast test worlds | `--fast-tick-seconds S` changes how long a tick takes at `fast`; refused unless the save folder has a `.throwaway` file | branch 295 | CLI | tick duration only | n/a | No | #295 (lead's answer 1), `infra/phase7_check.py` in wt295 |

### 1b. Villagers' day: needs, orders, plans, talks

| System | What it does | State | Reads from | Changes | Carried by | Thoughts? | Source |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Needs and routine | utility scoring: each villager does what scores highest (eat, sleep, talk, work, wander); `hunger`, `rest`, `social` are active; `warmth`, `safety`, `purpose` exist with `active: false` | merged (3 of 6 needs live) | `content/needs/`, `content/schedules/`, calendar, stores | needs, activity, position | `needs` and `activity` in `snapshot`; `needs` in `thought_request.villager` | No | `sim/routine.gd`, `content/needs/*.json`, design "Villagers" |
| Wandering and company | idle villagers stroll to nearby places (deterministic pick); the lonely walk to the closest idle villager | merged | villager id, tick, `wander_radius` | position | `activity` | No | decisions 0019, 0021 |
| Walking and paths | grid path finder; walk speed 15 m a tick; people can't walk through buildings | merged | places, projects | position | `x`, `z`, `place` in `snapshot` | No | `sim/path_finder.gd`, `sim-client.md` "Positions" |
| God orders | the sim carries out orders from `content/orders/`: `go_to`, `go_home`, `carry_on`, `gather`, `build`, `work_as`, `any_work`, `care_for`; timed orders end early on urgent need or bedtime | merged; `forbid_match`, `allow_match`, `cancel_building`, `stop_self_building`, `allow_self_building` on branch 289/302 | `god_orders` from the brain, content | villager `order`, jobs, projects | `god_orders` (brain to sim); `command_status` to clients | No | `sim/orders.gd`, `content/orders/`, decisions 0020, 0031, 0041; wt339 `content/orders/` |
| Pushback | cost score (what the order costs vs trust, fear, traits); cheap orders just run; above `think_above` 0.6 a `command` thought decides comply/grudging/refuse; trust moves with outcomes; **fear never changes** (only its start value) | merged | order, needs, schedule, trust, fear, traits | trust, order outcome | `thought_request` trigger `command`; `action_response.response` | Yes: one `command` thought per villager the order costs | `sim/pushback.gd`, `content/config/world.json` (`pushback`), decisions 0015, 0024; `sim/*.gd` grep: only `world.gd:195` sets fear |
| Negotiate and protest | counter-offers on the board; village-wide stoppage | design only (`negotiate` stays in the schema, off the menu) | n/a | n/a | `action_response.counter_offer` (schema only) | n/a | design "Pushback", decision 0035 "Not in Phase 6", `sim-brain.md` action_response |
| Command interpreter | turns typed text into a read-back plan, then orders after confirm | merged | `god_command` (villagers, menu) | nothing in the world | `god_command`, `command_plan`, `command_confirm`, `god_orders`; client `command`, `command_status`, `command_confirm` | Yes: one interpreter call per command | `brain/godworld_brain/interpreter.py`, `commands.py`, `sim-brain.md`, `sim-client.md` "Commands" |
| Morning plans and goals | each villager's morning thought picks up to 3 free-time goals (`go_to`, `talk_to`, `gather`, `carry_on`); plans also carry building proposals, board backing, and (branches) courtship, child names, dreams | merged (courtship/names on branch 289/290) | menu from content, `others`, `village_needs`, `open` requests | `villager.goals`, requests | `thought_request` trigger `morning_plan`; `action_response` `then`, `propose`, `back`, `courtship`, `child_name` | Yes: one per villager per day (children 6 to 15 every other day; 0 to 5 none) | `sim/plans.gd`, `sim/goals.gd`, decisions 0022, 0031, 0040 |
| Talks and meetings | two free villagers talk; a meeting thought writes one summary line and a tone; the line goes to both memories | merged | relationship, free-time goals | relationship score, memory | trigger `meeting`; `action_response.summary`, `tone`; `memory_event` kind `talk` | Yes: one per talk (skipped if the queue is busy; with branch 248, only `scale/max` of talks are asked about) | `sim/meetings.gd`, decisions 0022, 0027 |
| Talk topics and no-worship line | each talk gets a by-rule topic from today; every prompt that reaches the god says to talk plainly, no prayers | branch 353 (plain talk), branch 354 (topics) | memories, `Minds.to_tell` | prompt text only | brain-only; no message change | No extra | `brain/godworld_brain/talks.py`, `to_the_god.txt` (wt354); #353, #354 |
| Evening reflections | at bedtime each villager looks back on the day; the brain keeps the text | merged | the day's memories | brain memory only | trigger `evening_reflection`; the answer changes nothing in the sim | Yes: one per villager per day | `sim/reflections.gd`, design "When a villager thinks" |
| Thinking by personality | free thoughts scale 0.5x to 1.5x by curious/driven traits | branch 248 (`sim/curiosity.gd`) | traits | which talks get a thought | none | reduces/shifts thoughts | #248; `sim/curiosity.gd` (wt248); decision 0034 |
| Deep thoughts (scholars) | a scholar's thought gets 2x the memories and a longer answer (`depth: deep`) | merged (brain side reads `depth`); sim side of scholar offers merged with #272 | `thinking.deep_factor` | prompt size | `thought_request.depth` | Yes, about 2x the time per thought | `brain/godworld_brain/thoughts.py:144`, `content.py:42`, decision 0034 |
| Personality drift | once a week the evening reflection can also move up to 2 traits by at most 0.05 | branch 293 (not in the 339 stack) | reflection text | traits, a memory | `action_response.drift` | No extra (rides the reflection) | `sim/drift.gd` (wt293), #293 |
| Skills | design: skills improve with practice, kids inherit a head start | design only (`skills` in `thought_request.villager` is always `{}`; 0043 trades' practice is "a first, light version") | n/a | n/a | `thoughts.gd` sends `"skills": {}` | n/a | design "Villagers", `sim/thoughts.gd:118`, decision 0043 |

### 1c. Memory, minds, relationships, the god

| System | What it does | State | Reads from | Changes | Carried by | Thoughts? | Source |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Memories | the sim writes one-line events by rule; the brain stores them per world and villager in SQLite, with importance; on `hello` it forgets anything newer than the sim's tick | merged | `memory_event` | brain's SQLite (`memories`, `reflections`, `thoughts`) | `memory_event` kinds `talk`, `order`, `saw`, `did`, `need`, `god`, `death` (+ `courtship`, `wedding`, `birth` on branch) | No | `brain/godworld_brain/memory.py`, `app.py` (`roll_back`), `sim-brain.md` |
| Inspector minds | the PC inspector asks for a villager's latest thought, memories, reflection, no LLM call | merged | `mind_request` | none | `mind_request`, `mind_reply`, `villager_detail` | No | `sim/minds.gd`, `brain/godworld_brain/minds.py` |
| Relationships | a score -1 to 1 per pair; talks move it; stages `courting`, `engaged`, `married` | score merged; stages on branch 289 | meeting tone | scores, stages | `relationships` in `villager_detail`; `kin.stage` | No | `sim/relationships.gd`, decisions 0022, 0040 |
| Trust | every villager's trust in the god: starts 0.5, moves with obeyed/refused orders and hunger | merged | pushback outcomes, hunger | `trust` | `trust` in `villager_detail`, `thought_request.villager` | No | `sim/pushback.gd:73`, `sim/routine.gd:158` |
| Fear and punishments | fear is read in pushback but nothing in `sim/` changes it after a villager is made | design only for changing fear (punishment ladder is #330) | n/a | n/a | `fear` | n/a | `sim/world.gd:195`, #330 |
| Favor per village | a score per village for how much help it got; others notice | design only (design "Trust, fear and free will"); 0048 turned the "favor cost" into "people react" (#327) | n/a | n/a | not found | n/a | design "Trust, fear and free will", decision 0048, #327 |

### 1d. Gathering, goods, buildings, jobs

| System | What it does | State | Reads from | Changes | Carried by | Thoughts? | Source |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Gathering | work at a place until a load, carry it to the nearest store; places regrow slowly; free-time gathering from a plan | merged | places with `amount`, jobs | place `resources`, hands | `resources` in `snapshot` | No | `sim/gathering.gd`, decisions 0028, 0032 |
| Stores, goods, spoilage | stores hold counts per item; every unit is in exactly one place (made = stored + carried + in use + used); food spoils 5% a day, slower near a drying rack; reservations | merged | content items, buildings | goods | `stores` in `snapshot` | No | `sim/stores.gd`, decision 0030 |
| Meals, hunger and foraging | eat from a store; empty store sends hungry villagers foraging; hunger slows work and lowers trust | merged | needs, stores | food, trust | `activity` | No | `sim/meals.gd`, decision 0028 |
| Buildings and construction | data-driven projects (stages, cost taken from stores as work goes, builders); a finished project becomes a place and `world_static` is resent | merged (house, storehouse, drying rack, workshop; bakery needs tech `milling`) | `content/buildings/`, stores | projects, places | `projects` in `snapshot`; new place in `world_static` | No | `sim/construction.gd`, decisions 0030, 0031 |
| Crafting and tools | workshop recipes (tool = 2 wood + 1 stone, 60 min); a tool makes work 1.5x for 40 uses | merged | `content/recipes/`, stores | goods, `tool_uses` | `tool` in `villager_detail` | No | `sim/crafting.gd`, `sim/tools.gd` |
| Jobs and work hours | each morning a rule gives every adult a job from village shortfalls; 08:00 to 16:00; the god's `work_as` order wins | merged | stores, traits, jobs content | job | `job` in `snapshot` | No | `sim/jobs.gd`, `sim/work.gd`, decisions 0028, 0031 |
| Trades | each adult keeps a trade (picked from traits and need), practice raises speed up to 1.5x over 40 days; new trades fisher, farmer, healer, baker (content) | branch 303 (baker trade: issue #304, with milling) | traits, village needs | trade, practice | `trade`, `practice` in `villager_detail` | No | `sim/trades.gd` (wt339), decision 0043, #303, #304 |
| Self-building | each morning, at most 2 self-started projects, only if the building is known, affordable and a real need; god can cancel or switch off | branch 302 | `village_needs`, stores, techs | projects (`self_started`) | `self_started` in `projects`; orders `cancel_building`, `stop_self_building`, `allow_self_building` | No | `sim/self_build.gd` (wt339), decision 0043, #302; fix #372 "the god's building comes first" also on 302 |
| Fields and farmers | field building; planted in spring, tended in summer, harvested in autumn, nothing grows in winter; `farming.harvest` 240 | branch 300 | calendar, farmer job, techs | place `crop` state, food | `fields` in `snapshot` | No | `sim/farming.gd` (wt339), decision 0042, #300 |
| Baker trade and bread | baker works the bakery recipe; bread keeps longer | issue #304 only | n/a | n/a | n/a | No | #304 |
| Village needs lines | rules write up to 5 true lines ("food spoils, and there's no drying rack") for prompts and self-building | merged (5 lines on branch 300; kinds on 310) | stores, houses, buildings | prompt text | `proposals.village_needs` | No | `sim/village_needs.gd`, `sim-brain.md` |
| Guilds | 4+ people with one trade form a guild with a master | issue #340 only | n/a | n/a | n/a | No | #340 |
| Lamp oil and hearths | oil item, lit hearth and lamp per house | issue #341 only | n/a | n/a | would be per-house flags in `snapshot` | No | #341 |
| Low tide treasure | extra-low tides uncover finds on the beach | issue #343 only | n/a | n/a | n/a | No | #343 |
| Family belongings, heirlooms | tools and keepsakes belong to a person; a 10-basket home store belongs to a household; heirlooms at the 3rd owner | issue #348 only (lead approved the note in a comment) | n/a | n/a | would add `heirloom` to `villager_detail`; a new save table | No | #348 |
| Debts and rich/poor families | borrowing between households, work for a debt, wealth drift | issue #349 only | n/a | n/a | n/a | No | #349 |
| Thirst and wells | drinking is part of the day; wells share groundwater and can run low | issue #350 only | n/a | n/a | n/a | No | #350 |

### 1e. Request board, scholars, recaps, news

| System | What it does | State | Reads from | Changes | Carried by | Thoughts? | Source |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Request board | kinds `building`, `idea`, `help`; petitions show one request with a count; god answers yes / no / build it; unanswered building requests expire after 3 days; `max_open` 8, `offers_per_day` 3 | merged | morning plans, `village_needs`, scholars' ideas | `requests`, askers' memories (`god` kind) | `requests` in `snapshot`; client `request_answer` | No extra: asks ride the morning plan | `sim/requests.gd`, decisions 0033, 0036, 0041 |
| Build it to GitHub issue | "build it" opens a prefilled `villager-request` issue; lead then designs it without asking again; the fulfilment file tells the askers | merged (panel opens the link; sim never talks to GitHub) | `issue_text` | request status `being_made` | `issue_text` in an idea request; `content/fulfilments/` per #260 | No | decisions 0036, 0038; `schemas/fulfilment.schema.json` |
| Scholars and ideas | a scholar job (1 per 8 villagers) gets extra `idea` thoughts and posts ideas to the board | merged | `idea` request (problems, known) | request of kind `idea` | trigger `idea`; `action_response.idea` | Yes: 2 extra a day, scaled 0.5x to 1.5x | `sim/ideas.gd`, `sim/thinking.gd`, decision 0034 |
| Ideas push the tech tree | the `idea` answer can name a learnable tech, which gets 120 points and doesn't go to the board | issue #311 only | learnable techs | tech progress | `idea.techs`, `action_response.tech` (not in the contract yet) | No extra | #311 |
| Recaps ("while you were away") | if more than 360 game minutes (6 hours) passed since `last_seen_tick`, one `recap` thought; reply goes to that client only | sim and brain merged; panel card on branch 254; PC on branch 370 | chronicle lines, reflections | nothing | `hello.last_seen_tick`; trigger `recap`; `recap` message | Yes: 1 per qualifying connect, queued like a command | `sim/recaps.gd:13` (SHORT_BREAK), `brain/godworld_brain/recaps.py`, decision 0036, #254, #370 |
| Chronicle (recent lines) | one line per event: talks, finished buildings, answers to requests, courtships, accidents; the last 200 kept | merged | events | world chronicle | feeds `recap` and `news` | No | `sim/chronicle.gd`, decision 0040 |
| History and daily news | permanent list of births, weddings, deaths, firsts, "made" requests (+ tech, feud kinds); at midnight one `news` thought writes 1 to 2 sentences from the day's lines | branch 291 | chronicle | history, news | `history` and `news` messages; trigger `news` | Yes: 1 per day with any line | `sim/news.gd` (wt339), `brain/godworld_brain/news.py`, #291 |
| Phone alerts | a watcher client turns history entries (birth, wedding, death) into pushes: at most 1 per game hour, none 22:00 to 07:00 (held to 07:00), off-switch file | branch 294 | `history` message | `notify.sh village` | `infra/village_alerts.py` as a `watcher` client | No | #294 |
| Era change and festival | when every `key_techs` of the era is known the world moves to `next`, with a 720-minute festival, a history `era` entry and a push | issue #312 only (era and tech *files* exist: `content/eras/`, `schemas/era.schema.json`; no code reads eras) | techs, `content/eras/` | world era, festival activity, prompts | `era` in `world_static` and `snapshot` (not in the contract yet) | No | #312, `content/eras/medieval.json`, decision 0045 |
| Era-aware prompts | the era's `prompt` line goes first in every thought | issue #312 only | era | prompt | n/a | No | #312 |

### 1f. Life cycle

| System | What it does | State | Reads from | Changes | Carried by | Thoughts? | Source |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Ageing and growing up | +1 year each season; 0 to 5 no thoughts, 6 to 15 follow a parent, from 12 help at half speed, 16 adult | merged | calendar | age, life stage | `age`, `life_stage` | No (children 6 to 15 get a plan every other day) | `sim/ageing.gd`, decisions 0039, 0040, `content/config/world.json` (`ageing`) |
| Old age and illness | from 60 slower; from 70 each birthday has a growing death chance; ill for a game day first; care can save with 0.5 | merged | age, `care_for` order | `health: ill` | `health` in `snapshot`/`villager_detail`; `help` request | No | `sim/ageing.gd`, decision 0041 |
| Death, funerals, graves, mourning | die of old age or 3 days of starving; funeral next morning with everyone; a grave; mourners sad 3 days; the dead stay in the save | merged | ageing, hunger | dead list, goods go to the nearest store | `graves` message; `memory_event` kind `death`; `mourning` in `thought_request` | No | `sim/deaths.gd`, decisions 0039, 0040 |
| Families (kin) | partner, parents, children, siblings; used for `kin` in prompts and the tree | merged (`families.gd`); client `families` message on branch 292 | villager state | none | `kin` in `thought_request` and `villager_detail`; `families` message | No | `sim/families.gd`, `sim-client.md` (wt339) "Families" |
| Courting, engagement, weddings | ask in a morning plan, answer in the next; 3 days courting before a proposal; wedding 2 days later at the well; the god can forbid but not force | branch 289 | morning plans, relationships | stages, a wedding event | `thought_request.villager.courtship` (`ask`, `answer`, `can_end`); `action_response.courtship`; orders `forbid_match`, `allow_match` | No extra | `sim/courting.gd` (wt339), decision 0040, #289 |
| Households | married couples move into a house with free beds, else ask for a house on the board | branch 290 | houses, beds | residents | `houses` in `snapshot` | No | `sim/households.gd` (wt339), decision 0040, #290 |
| Births and names | married couple with a free bed and 3 days of food, 10% a day, child 3 days later; parents pick a name from `content/names/first.json` in a morning plan; no births at 30 villagers | branch 290 | food days, beds, cap | new villager, memory `birth` | `thought_request.name_child`; `action_response.child_name`; `expecting` in `villager_detail` | No extra | `sim/births.gd` (wt339), decision 0040, #290 |
| Newcomers by boat | each season a rule weighs how many young singles have nobody to marry; a boat brings 1 or 2 unrelated adults | issue #356 only (decision 0051) | marriage rules, beds, food | new villagers | `history` kind `arrival` (not in the contract yet) | No | #356, decision 0051 |

### 1g. Living world (Phase 7.5)

| System | What it does | State | Reads from | Changes | Carried by | Thoughts? | Source |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Tiredness | builds up over days of long work, slows work down to 0.7x | branch 316 | hours worked/slept | tiredness | not sent | No | `sim/tiredness.gd` (wt339), #316 |
| Work accidents | once per adult per working day; `injured` for 4 days (2 with a healer); nobody dies | branch 316 | tiredness, tool wear | `health: injured` | `health` | No | `sim/accidents.gd` (wt339), #316 |
| Sickness and diet | ordinary sickness spreads in homes and talks; food is tracked by source and a poor diet raises the chance; can kill only the starving or ill elders | branch 317 | diet, season, contacts | `health: sick`, food source tags | `health`; death cause `sickness` | No | `sim/sickness.gd`, `sim/diet.gd` (wt339), #317 |
| Overuse and bad seed | regrowth slows as a place empties; a bad harvest leaves less seed | branch 318 | place `amount` | regrowth, plantable fields | chronicle lines only | No | `sim/overuse.gd` (wt339), #318 |
| Rats | each store has a level; rats eat up to 3% a day; a drying rack lowers it; cats later (#347) | branch 319 | store contents | goods | activity text ("clearing rats out of ...") and a chronicle line | No | `sim/rats.gd` (wt339), #319 |
| Evenings at the well, habits | people drift to the well at dusk; a free-time thing done on most days becomes a habit | branch 320 | `social`, friends, time | positions, habits | `habits` in `villager_detail`, in the prompt | No | `sim/evenings.gd`, `sim/habits.gd` (wt339), #320 |
| Family reputation | per family: generous/grasping, hard-working/idle, peaceful/quarrelsome; fades over a generation | branch 338 | helping, work, quarrels | strangers' starting score | `reputation` in `villager_detail` and `thought_request` | No | `sim/reputation.gd` (wt339), #338 |
| Feuds and marriage ties | grudges spread to families; a feud keeps people apart; at most 2 feuds under 30 villagers | branch 339 | quarrels, broken engagements | relationships, courting odds | `feuds` in `villager_detail`; `others[].feud`; `history` kind `feud` | No | `sim/feuds.gd` (wt339), #339 |
| Taboos and the monument | the village starts to avoid acts that were followed by bad things twice in a year; a monument lists big failures | issue #342 only | n/a | n/a | n/a | No | #342 |
| Weather | one weather for the island (clear, cloudy, rain, storm, snow, drought) with a temperature | issue #344 only (`situation.weather` exists in `thought_request` but is left out) | season | fields, work outdoors | `snapshot` weather and temperature (not in the contract) | No | #344, `schemas/messages/thought_request.schema.json:171` |
| Mud, floods, cold | wet paths are slower; heavy rain floods low fields; `warmth` need turns on | issue #345 only | weather | fields, health | n/a | No | #345, `content/needs/warmth.json` |
| Livestock and fences | animals as numbers in a pen, daily rules, meat is food (decision 0050) | issue #346 only (note approved by lead) | feed, season | goods | counts per pen/field to clients | No | #346, decision 0050 |
| Dogs, cats, geese | few entities that walk about | issue #347 only | n/a | n/a | n/a | No | #347 |

### 1h. Techs and eras (Phase 8)

| System | What it does | State | Reads from | Changes | Carried by | Thoughts? | Source |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Tech learning | each villager-hour of work in a listed job adds a point to every learnable tech; need pressure 1.5x; scholars add 40 | branch 310 | jobs, village needs | known techs, effects (`farming_harvest`, `work_speed`, `spoil_factor`), unlocks (`requires_tech`) | `techs` message; `history` kind `tech` | No | `sim/techs.gd` (wt339), decision 0045, #310 |
| The 30 Medieval techs | data files, 8 marked key for the Renaissance | branch 309 (the 8 key techs are named in `content/eras/medieval.json` on main) | n/a | n/a | n/a | No | `content/techs/` (wt339), `content/eras/medieval.json`, #309 |
| Knowledge page | era, known and learnable techs | issue #313 only | `techs` message | n/a | `techs` message | No | #313 |
| Phase 8 check | fast world to the Renaissance, then 3 days on staging | issue #314 only | n/a | n/a | n/a | No | #314 |

### 1i. Powers, talking, society (Phases 7.6 and 8.5)

| System | What it does | State | Reads from | Changes | Carried by | Thoughts? | Source |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Powers (gifts, blessings) | one data-driven way to run any power (a spot, a villager, or nothing), free, no cooldown | issue #326 only | n/a | goods, health, builds | one client message (not designed) | No | #326, decisions 0048, 0049 |
| Reactions to help and favorites | a lot of help lowers work and raises asks; favoring one family makes others trust less | issue #327 only | n/a | trust, work speed | text on the panel (no message) | No | #327 |
| Weather powers | rain, clear sky, calm a storm | issue #328 only (needs #326, #344) | n/a | weather | n/a | No | #328 |
| Omens and dreams | lights in the sky; a dream text in one villager's next morning plan | issue #329 only | n/a | memory, prompt | n/a | No extra | #329 |
| Punishment ladder | warning, withholding, hardship, sign, severe (can kill, last resort, asks to confirm with the name) | issue #330 only | n/a | trust, fear, health | n/a | No | #330, design "Punishment" |
| Terraforming | raise or lower land, carve streams, plant forests | issue #331 only (note first; "The island is flat today.") | n/a | ground | n/a | No | #331 |
| Live chat with one villager | free typing, answers in character, front of the queue | issue #332 only | memories, traits, trust | one memory after | not designed | Yes: one per answer | #332, decision 0049 |
| Letters from villagers | rule picks who writes (big event, worry, thanks); at most 3 a real day; one push a day, none at night | issue #333 only | n/a | n/a | not designed | Yes: one per letter | #333, decision 0049 |
| Powers menu, chat, letters (panel) | tap a power and a spot; chat screen; letters page | issue #334 only | n/a | n/a | n/a | No | #334 |
| Leaders | adults back whoever they trust; new leader's short speech; speaks for the village | planned in Status #337 (no issue yet) | trust, reputation, feuds, marriages | leader | n/a | Yes: one thought for the speech | #337, decision 0049 |
| Laws, festivals, crime and justice, money | laws from what goes wrong; leader decides sentences; god can pardon or punish; barter then coins after `markets` | planned in Status #337 (no issues yet); design rows | n/a | n/a | n/a | not stated | #337, decision 0049, design "Society and culture" |

### 1j. The world beyond the first village

| System | What it does | State | Reads from | Changes | Carried by | Thoughts? | Source |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Settlers and more villages | boats, settlers, fog, village names, trade routes, diplomacy, migration | design only (Phase 12 has no open issue; decision 0017 "Travel between places on the map should be hard") | n/a | n/a | `god_command.scope` has no village form ("villages come later") | design: villages you are not watching run cheaper | design "The continent", decisions 0017, 0048, `sim-brain.md` |
| Dangers (disasters, wildlife, fire, raids) | medium danger with warning signs | design only apart from the Living world pieces above | n/a | n/a | n/a | n/a | design "Danger" |

### 1k. Brain, saves, thought budget

| System | What it does | State | Reads from | Changes | Carried by | Thoughts? | Source |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Thought queue | one model, one thought at a time; priority `command` > `emergency` > `event` > `morning_plan` > `meeting` > `evening_reflection` > `idea`; `recap` ranks as `command`; the limit is 20 waiting and the least important, oldest first, is dropped | merged | `thought_request` | `action_response` (`ok`, `dropped`, `failed`) | WebSocket `/v1/sim` | n/a: it is the budget | `brain/godworld_brain/thought_queue.py:20,23`, `config.py:14`, `sim-brain.md` |
| Thought budget | measured 3.7 thoughts a minute (Gemma 4 E4B, 8 threads) on the dev VM; about 25 s for a big thought on the live VM at 10 threads | measured | model, cores | n/a | `/v1/stats` | n/a | decision 0001, #244 comments |
| Brain link | the sim dials the brain; one sim at a time; a second one is refused; memory is keyed by world id | merged | n/a | n/a | `hello` with `world_id` | n/a | `brain/godworld_brain/sim_link.py:1,38`, `memory.py` |
| Model | local Gemma 4 E4B via llama.cpp on CPU; desktop GPU routing | CPU merged; GPU/model routing design only | n/a | n/a | n/a | n/a | decision 0001, design "Model choice" |
| Saves | SQLite per world; autosave every game hour; format v8 on main, v12 on the 339 stack; every change needs a migration and an old-save test | merged | world state | n/a | `sim/save_store.gd:23` (main 8), wt339 `:25` (12) | n/a | `sim/save_store.gd`, CLAUDE.md "Every PR must" |
| Content, schemas | JSON files in `content/`, checked by `schemas/` in CI | merged | n/a | n/a | n/a | n/a | `content/README.md`, `schemas/README.md` |
| Hot reload, debug console, event log, stats dashboard, model routing | listed as Core or Planned in design | design only (nothing found in `sim/`, `brain/`, `panel/`) | n/a | n/a | n/a | n/a | design "Under the hood", "Watching the world" |

### 1l. Clients, art, infra

| System | What it does | State | Reads from | Changes | Carried by | Thoughts? | Source |
| --- | --- | --- | --- | --- | --- | --- | --- |
| PC app | free camera, inspector, command box, speed panel, request panel, village panel; on branch 370 also cards for trade, partner, parents, habits, reputation, graves, a chronicle window and a recap | merged (first list); branch 370 (the rest) | `snapshot`, `villager_detail`, `graves`, `families`, `history`, `news`, `recap` | sends `command`, `set_speed`, `request_answer`, `inspect` | WebSocket `/v1/client` | No | `sim/client/*.gd`, #370 |
| Phone panel | cards, map, command box, speed, request board; on branch 292 families screen and news and history; on branch 254 a recap card | merged (first list); branches 292, 254 | same messages | sends the same | WebSocket `/v1/client` with `hello.kind: panel` | No | `panel/README.md`, decision 0036, #292, #254 |
| Art look and models | the Harvest palette, toy-like people, no outlines; a look-test scene; models for every decided thing, buildings first | `docs/art-bible.md` merged; look test on branch `323-look-test` (artist, not read); models issue #375; no `.glb` in the repo | n/a | n/a | n/a | No | decisions 0044, 0047, 0052, #323, #375 |
| Sound and music | nature sounds, music by season, time and era, made-up voices | design only | n/a | n/a | n/a | No | design phase 9, decision 0048 |
| Staging world | `godworld-staging` unit, panel unit, brain unit, auto-deploy timer (every 10 minutes), nightly and pre-deploy backups, restore script | merged | `main` | staging world | `infra/*.sh`, `infra/systemd/` | n/a | `infra/README.md` |
| Live world | going live after the art pass; three families wash ashore; nightly update with backup and roll back; kill switch | design only for the deploy, backups and kill switch (no live script, unit, or issue found; lead has a shell, decision 0037) | n/a | n/a | n/a | n/a | design "How a change ships", decisions 0037, 0048, `infra/` listing |
| Dev tools | `make dev`, Windows launcher, the agent mailbox, PC mailbox for the artist, watchdog, phase check scripts | merged | n/a | n/a | n/a | n/a | `infra/README.md`, decision 0038 |

---

## 2. Where two systems touch and nobody has said how

Each item was checked against the decisions and the issues for an answer first. A quote is written `"..." (src: root:path)`, where `main:` is the repo root on main, `wt339:` the stacked branch worktree, and `inv:` the downloaded issue (file number = issue number).

**2.1 A flood and a field (#345 and #300, with #331)**
Unclear: the island has no height, and nothing says which fields count as "low" or "near water". The only rule on where fields go is a distance from the middle.

- Flood side: "long heavy rain floods low fields near water" (src: inv:345.md)
- Ground side: "The island is flat today." (src: inv:331.md)
- Field side: "The search for a site looks only within 24 m of the middle." (src: inv:300.md)

**2.2 A village law or a taboo and the god's order (laws in #337, taboos #342, pushback)**
Unclear: how a law or a taboo enters the pushback cost score. The score has six cost terms (eating or talking, sleep, ignored need, trip, replacing a plan goal, leaving work); none is about a rule of the village. Only the taboo issue says the god wins, and nothing says what a law does.

- Design: "Villagers make their own rules" (src: main:docs/design.md)
- Decision: "The leader decides by the village's own laws" (src: main:docs/decisions/0049-powers-and-society-basics.md)
- Taboo: "The god's order overrules it, and the person may be uneasy about it." (src: inv:342.md)

**2.3 A second village and the one brain queue (Phase 12, the thought queue)**
Unclear: how thoughts are shared between villages. The brain takes one sim at a time and has one queue, and the thought request carries no village. The design says the budget follows the viewer.

- Design: "Villages you’re not watching run at the light or abstract detail level, so the thought budget goes to wherever you’re looking." (src: main:docs/design.md)
- Contract: "villages come later" (src: main:docs/contracts/sim-brain.md)
- Brain: "One sim at a time." (src: main:brain/godworld_brain/sim_link.py)
- Budget: "about 25 s for a big thought" (src: inv:88.md)
- Research: "we gotta do hella research on optimization" (src: main:docs/decisions/0048-the-road-to-the-real-world.md)

**2.4 A live chat and the queue's order (#332, decision 0049)**
Unclear: where a chat ranks against a typed command, and what happens to the 20-slot queue limit while a chat holds the front. The queue has seven kinds and no chat kind. The contract calls the six-kind order the design's order, with `command` first.

- Decision: "A live chat goes to the front of the thought queue." (src: main:docs/decisions/0049-powers-and-society-basics.md)
- Issue: "nobody loses their morning plan" (src: inv:332.md)
- Contract: "That is the design's priority order, highest first, and the brain sets the queue priority from it." (src: main:docs/contracts/sim-brain.md)

**2.5 A chat that wakes someone, and tiredness (#332 and #316)**
Unclear: whether a woken sleeper loses sleep that tiredness counts. Also whether a chat with a child under 6 is allowed at all.

- Chat: "Sleeping people get woken up, and may grumble." (src: inv:332.md)
- Tiredness: "only extra work, bad nights and hunger do" (src: inv:316.md)
- Age: "at home, no thoughts, looked after by whoever is home." (src: main:docs/decisions/0040-phase-7-brief.md)
- Chat: "Children talk like children." (src: inv:332.md)

**2.6 A weather power, natural weather, help and taboos (#328, #327, #330, #342)**
Unclear: three things. (a) Whether rain called by the god for a drought counts as "help" for the reaction rule. (b) Whether a god-made storm, flood or "hardship" counts as an event that a taboo, accident, reputation or feud rule can blame on something. (c) Whether natural and god-made weather share one weather state.

- Help: "Help in a real emergency (hunger, sickness, a disaster) doesn't count toward it." (src: inv:327.md)
- Weather power: "It has the same effects as natural weather on fields, paths and warmth." (src: inv:328.md)
- Punishment: "storms over their fields, blighted crops, broken tools" (src: main:docs/design.md)
- Taboo: "when something bad follows the same kind of act twice within a year" (src: inv:342.md)
- Luck: "Others may think it was luck." (src: inv:328.md)

**2.7 The era festival, weddings and funerals, and work (#312, #289, decision 0040)**
Unclear: which comes first when they fall on the same day, and what happens to work and to a famine. Courting has its own one-at-a-time rule, and the era issue has none.

- Era: "Adults stop work and gather at the well (or the village middle), children play" (src: inv:312.md)
- Courting review: "One wedding or funeral at a time, with the funeral first." (src: inv:289.md)
- Funeral: "A funeral the next morning that everyone comes to." (src: main:docs/decisions/0040-phase-7-brief.md)

**2.8 Newcomers and the cap of 30, and a guild's newcomers (#356, decision 0040, #340)**
Unclear: whether boats count toward the cap. Births stop at 30 and a boat is stopped only by famine, no room or a recent boat. A guild "lets in" newcomers, and #356 gives a boat's newcomers "a trade the village is short of", with no word on how the two meet.

- Cap: "No births once there are 30 villagers." (src: main:docs/decisions/0040-phase-7-brief.md)
- Boat: "No boat comes in a famine, without room" (src: inv:356.md)
- Guild: "A guild lets in fewer newcomers when its trade has plenty of hands, and more when it's short." (src: inv:340.md)

**2.9 Boats that bring newcomers and boats as a tech (#356, decision 0017, design)**
Unclear: whether a boat of newcomers needs a boat tech. The 30 Medieval techs (`content/techs/` on 339) contain no boat tech, and the design says boats come from a tech for leaving.

- Design: "once the island fills up and boatbuilding is known" (src: main:docs/design.md)
- Boat: "A boat brings 1 or 2 adults of 18 to 30" (src: inv:356.md)
- Travel: "Leaving the island needs boats (already in the design)." (src: main:docs/decisions/0017-travel-is-hard.md)

**2.10 A gift, who owns it, and who counts as helped (#326, #348, #349, #327)**
Unclear: gifts land at a spot; tools in a store belong to the village but "whoever takes one owns it"; wealth counts tools; and favoring one family feeds feuds. Nothing says whose a gifted tool is, or whether a gift is "help" that counts toward a family.

- Gift: "They land there, and people carry them to a store." (src: inv:326.md)
- Tools: "A tool in a store is the village's. Whoever takes one owns it." (src: inv:348.md)
- Wealth: "#349 counts wealth in tools, keepsakes and animals, never in food." (src: inv:348.md)
- Favorites: "One person or family helped far more than others: the others trust the god a little less" (src: inv:327.md)

**2.11 A broken fence and "another family's field" (#346, #348)**
Unclear: who owns a field. The belongings note keeps fields with the village, and the fence issue speaks of one family's field.

- Fence: "If it's another family's field, it's a small quarrel (#339)." (src: inv:346.md)
- Ownership: "fields, big stores and the gathering places stay the village's" (src: inv:348.md)

**2.12 Wells that run dry and "the well" (#350, decisions 0040, #320)**
Unclear: several wells against the one well that weddings, evenings and the "go to the well" command use. `content/places/` has one `well`, and no well building exists on main or on 339 (the tech `wells` unlocks nothing, `requires_tech` names no tech `wells`).

- Wedding: "a wedding at the well (the village's meeting spot) that everyone comes to" (src: main:docs/decisions/0040-phase-7-brief.md)
- Wells: "ask for another well" (src: inv:350.md)
- Evening: "drift to the well (or the village middle)" (src: inv:320.md)

**2.13 "The god can support someone" for leader (decision 0049, #326)**
Unclear: which power does it. Powers are defined as data files; the listed ones are gifts, blessings, weather, omens, dreams, punishments and terraforming.

- Leader: "The god can support someone, and people notice." (src: main:docs/decisions/0049-powers-and-society-basics.md)
- Blessings: "Blessings:** a better harvest for one field, a sick or injured person gets well, a building goes up faster for a day." (src: inv:326.md)

**2.14 A village sentence of "extra work", debts, and punishments (decision 0049, #349, #330)**
Unclear: whether "extra work" from the leader is limited like work for a debt, whether children can be sentenced, and whether a village sentence is a "punishment" in the ladder.

- Justice: "an apology, paying it back, or extra work" (src: main:docs/decisions/0049-powers-and-society-basics.md)
- Debt: "Work for a debt is limited: never more than a few days a season, never by children, and it ends when the debtor dies." (src: inv:349.md)
- Ladder: "Children can never be punished." (src: inv:330.md)

**2.15 Pushes from the alert watcher: eras, arrivals and letters (#294, #312, #356, #333)**
Unclear: the watcher only pushes three kinds, holds night pushes to 07:00 and sends at most one an hour. The era issue wants a push at night, the arrival issue says "like a birth", and the letter issue says "none at night" (held versus dropped).

- Watcher: "Births, weddings and deaths only, from `history`." (src: inv:294.md)
- Night: "What happens at night is held and sent as one push at 07:00." (src: inv:294.md)
- Era: "sends it as a push even at night, since it's rare" (src: inv:312.md)
- Arrival: "which the alert watcher (#294) treats like a birth" (src: inv:356.md)
- Letters: "The phone-alert watcher pushes at most one a day, the most important, and none at night." (src: inv:333.md)

**2.16 Summarised days (time skip) and the daily and hourly rules (Phase 10, #350, #346, #310)**
Unclear: how rules that run once a day, at midnight or on the hour (sickness, rats, animals, techs, news) run when days are summarised.

- Design: "Whole days are computed as summaries" (src: main:docs/design.md)
- Animals: "All rules run once a day," (src: inv:346.md)
- Place: "Its place gets decided later, because jumping years ahead on a permanent world is a big choice." (src: main:docs/decisions/0048-the-road-to-the-real-world.md)

**2.17 The live start (Phase 11) and the world a new save starts with**
Unclear: what the live world contains on day one. A new world starts from `content/places/` (3 houses, a well, a food store holding 90 food from `starting_stock`, and 7 gathering places), and on the 339 stack no tech is known.

- Live: "the three starting families wash ashore on an empty island with a few supplies, and build everything" (src: main:docs/decisions/0048-the-road-to-the-real-world.md)
- Start: "the places and the starting villagers" (src: main:sim/new_world.gd)
- Art: "the wreck the first families wash ashore with, crates and barrels" (src: inv:375.md)

**2.18 The era swap and models that follow techs (decisions 0045 and 0047)**
Unclear: what picks a building's look: the era or two known techs.

- Era: "Until Phase 9's art exists, the new era's look is the same models" (src: main:docs/decisions/0045-phase-8-eras.md)
- Techs: "two sets of building models" (src: main:docs/decisions/0047-art-bible-choices.md)
- Design: "Building styles, clothes and tools swap to the new era’s assets" (src: main:docs/design.md)

---

## 3. Contradictions

Between the design, the decisions, the issues and the code. A later decision that clearly replaces an earlier one is not listed, but a design text that still says the old thing is.

**3.1 The recap threshold: the contract says one game hour, the decision and the code say six.**

- Contract: "If more than a game hour has passed since then" (src: main:docs/contracts/sim-client.md)
- Decision: "If more than 6 game hours have passed" (src: main:docs/decisions/0036-panel-and-request-board.md)
- Code: `const SHORT_BREAK := 360` (src: main:sim/recaps.gd)

**3.2 Who the panel sends commands to: the brain (contract) or the sim (decision and code).**

- Contract: "The panel (phase 6) posts the same body to the brain directly." (src: main:docs/contracts/sim-brain.md)
- Decision: "it connects straight to the sim's client WebSocket" (src: main:docs/decisions/0036-panel-and-request-board.md)
- Code: the brain's only routes are `/v1/sim`, `/v1/health` and `/v1/stats` (main:brain/godworld_brain/app.py); the panel's `hello` is `kind: panel` to the sim.

**3.3 Whether the repo is private.**

- Design: "One private GitHub monorepo under gwbrickner (name to pick)" (src: main:docs/design.md)
- Rule: "## The repo is public" (src: main:CLAUDE.md)

**3.4 Who has a shell on the live VM.**

- Infra notes: "Agents never get a shell on" (src: main:infra/README.md)
- Decision: "gets SSH access to the" (src: main:docs/decisions/0037-lead-on-the-live-vm.md)
- CLAUDE.md says lead has one and the builder doesn't, so the infra notes are the odd one out.

**3.5 Needs the design says drive behaviour, and the three that are switched off.**

- Design: "hunger, rest, warmth, safety, social and purpose" (src: main:docs/design.md)
- Content: `"active": false` in `content/needs/warmth.json`, `safety.json` and `purpose.json`. Only #345 turns `warmth` on; nothing found for the other two.

**3.6 Letters: the design says "Someday" and from the leader, the decisions put them in Phase 7.6 and from any villager.**

- Design: "The village leader writes to you about how things are going" (src: main:docs/design.md)
- Decision: "villagers writing to him first when something is on their mind" (src: main:docs/decisions/0048-the-road-to-the-real-world.md)

**3.7 Who approves a contract change.**

- Contracts README: "only after Graeson approves" (src: main:docs/contracts/README.md)
- Contract: "needs Graeson's approval, like any contract change" (src: main:docs/contracts/sim-brain.md)
- Decision: "Lead makes every other decision (contracts, schemas, save format" (src: main:docs/decisions/0013-role-split.md)
- Same file, other line: "Changes are lead's call (decision 0013)" (src: main:docs/contracts/sim-brain.md)

**3.8 The panel's stack: CLAUDE.md says lead will choose it, decision 0036 already did.**

- CLAUDE.md: "stack chosen by lead when phase 6 starts" (src: main:CLAUDE.md)
- Decision: "There's no framework, no build step and no npm dependencies" (src: main:docs/decisions/0036-panel-and-request-board.md)

**3.9 The design's list of when a villager thinks has six kinds; the queue has `idea`, `recap`, and (on the branch) `news`.**

- Design: "Evening reflection on the day’s memories." (src: main:docs/design.md)
- Contract: "That is the design's priority order" (src: main:docs/contracts/sim-brain.md)
- Code: `PRIORITY = ("command", "emergency", "event", "morning_plan", "meeting", "evening_reflection", "idea")` (main:brain/godworld_brain/thought_queue.py:20)

**3.10 "Adults" and courting.** Decision 0040 says adults from 16 may court; the rule in force is 18, plus a 15-year age gap, set in a comment on #289 and in config. Neither is in `docs/decisions/`.

- Decision: "two unrelated adults who are close friends" (src: main:docs/decisions/0040-phase-7-brief.md)
- Adult age: "At 16:** they're adults and get a job." (src: main:docs/decisions/0040-phase-7-brief.md)
- Comment: "at most 15 years apart, and courting from 18" (src: inv:289.md)

**3.11 The Phase 7.5 check: lead asked for 30 villagers and a food minimum per year, the check issue says 15.**

- Lead on #300: "please run the balance checks at 30 villagers as well as at 15" (src: inv:300.md)
- Lead on #300: "report the lowest days of food each year" (src: inv:300.md)
- Check: "15 villagers for 10 game years with every hazard on, 3 different seeds." (src: inv:351.md)

**3.12 Script and user names of the mailbox for the PC: issue body versus the notes.**

- Issue: "`infra/gemini-mail.sh`, the only command the key may run." (src: inv:305.md)
- Notes: "`pc-mail.sh` lets an agent on the PC" (src: main:infra/README.md)

**3.13 Design rows still describing things as live or core with nothing built and no phase.**

- Negotiate: "Posts a counter-offer to the request board" (src: main:docs/design.md); decision 0035 "`negotiate` stays off the menu" and no issue exists for it.
- Hot reload: "The server loads it at startup and can hot-reload it" (src: main:docs/design.md); no code found (`hot-reload` and `reload` only in the design).
- Kill switch: "one command on your phone panel freezes live updates until you lift it" (src: main:docs/design.md); nothing found in `panel/`, `infra/` or `sim/`.

---

## 4. What a player should see that no message carries yet

"Carries" means a message in `docs/contracts/` or `schemas/messages/` (main, or the 339 stack where the contract was already extended). For each: which of the PC app and the phone panel is meant to show it, and what is missing.

### 4a. No message or field carries it

| # | What the player should see | Says so | PC app | Phone panel | What's missing |
| --- | --- | --- | --- | --- | --- |
| 1 | The era (name) and the era festival | "The era and the era festival in the header and the news." (src: inv:313.md); "Lead adds it, the `history` kind and the config on your branch" (src: inv:312.md) | not mentioned in any issue | yes (#313) | no `era` field in `welcome`, `world_static` or `snapshot`; no `era` history kind (kinds today: birth, wedding, death, first, made, tech, feud) |
| 2 | Weather and temperature | "carries the weather and temperature" (src: inv:344.md) | not mentioned | not mentioned | not in `snapshot`; only the brain's `situation.weather` exists |
| 3 | Lit hearths and lamps per house | "Snapshots say per house whether the hearth and the lamp are lit" (src: inv:341.md) | not mentioned | not mentioned | `houses` has only `place`, `beds`, `residents` |
| 4 | Animals in pens and fields, loose animals, dogs, cats and geese | "the count per kind at a pen or in a field, and whether they're loose" (src: inv:346.md) | yes (draw them) | not mentioned | nothing; also nothing for walking entities (#347) |
| 5 | The monument's lines | "The panel can show its lines." (src: inv:342.md) | not mentioned | yes | nothing; also no `history` kind for a taboo or a monument line |
| 6 | Heirlooms and what a person owns | "villager_detail shows it" (src: inv:348.md) | yes (inspector) | not mentioned | no field in `villager_detail`; nothing for debts or a family's wealth (#349) |
| 7 | A guild forming, getting a master or ending | "Chronicle and history lines when one forms, gets a new master or ends." (src: inv:340.md) | via history | via history | no `guild` history kind |
| 8 | A newcomer's arrival | "history line, kind arrival" (src: inv:356.md) | via history | via history | no `arrival` history kind |
| 9 | The result of a power ("done or the reason it couldn't"), the powers menu, a spot to tap | "answers with done or the reason it couldn't" (src: inv:326.md); "The PC client gets the powers menu too." (src: inv:334.md) | yes | yes | no client message for running a power, none for its answer |
| 10 | A live chat (the reply, "thinking", closing) | "A chat screen that shows when they're thinking" (src: inv:334.md) | not mentioned | yes | no chat message either way |
| 11 | Letters and which are unread | "Letters wait in the panel until read." (src: inv:333.md) | not mentioned | yes | no letter message; no "answer with a line" message |
| 12 | How the village reacts to help ("people have started waiting for your gifts") | "The panel shows it in plain words, not as a bar" (src: inv:327.md) | not mentioned | yes | nothing carries the words or the state |
| 13 | Each village's name, favor, banner and culture; fog on the continent | "Each village has its own name, banner colors and culture traits" (src: main:docs/design.md); "Each one can be addressed on its own and shown more or less favor" (src: main:docs/design.md) | design only | design only | `world_static` is one island with one list of places; no village in any message |
| 14 | The leader, their speech, the village's laws, a sentence the god may pardon or punish harder | "He reads about it and can pardon or punish harder." (src: main:docs/decisions/0049-powers-and-society-basics.md) | not mentioned | not mentioned | no message for any of it; no answer message for a pardon |
| 15 | Prices, coins, barter | "barter first, then coins after the tech `markets`" is in Status #337 (src: inv:337.md) | not mentioned | not mentioned | nothing |
| 16 | Omens seen in the sky | "lights in the sky at a chosen time" (src: inv:329.md) | design only | not mentioned | no event that tells a client to draw it |
| 17 | The shape of the ground after terraforming | "A short design note first (what the ground is stored as" (src: inv:331.md) | design only | the 2D map | `world_static` has `island_radius` and places with `x`, `z` and size; no ground |
| 18 | Rumors in the inspector; place names on the map | "shown in the inspector" and "shown on the map and used in talk" (src: main:docs/decisions/0026-overnight-ideas.md) | yes | yes (map) | no field in `villager_detail`; no name on a place beyond `label` |
| 19 | Stats graphs of population, food, trust and favor over time | "Graphs of population, food, trust and favor over time" (src: main:docs/design.md) | design only | design only | no message of numbers over time |
| 20 | Which sound to play (nature, village, music by season, time and era) | "Nature and village sounds that match what happens" (src: main:docs/design.md) | yes | no | nothing says the client reads events; there is no event stream beside `snapshot` |
| 21 | Finds on the beach at low tide | "uncovers 1 to 3 finds on the beach for a few hours" (src: inv:343.md) | not mentioned | not mentioned | no place or item for a find |

### 4b. Carried by a message, but neither client reads it yet (checked by grep in `panel/*.mjs` on 339 and `sim/client/*.gd` on 370)

- `techs` (branch 310): the panel's Knowledge page is #313 (issue only); no PC window is planned in any issue (not found).
- `houses` (branch 290) and `self_started` on projects (branch 302): neither client uses them.
- `fields` (branch 300): "Fields aren't drawn in the clients yet." (src: inv:300.md)
- `expecting`, `trade`, `practice`, `habits`, `feuds` in `villager_detail`: the PC inspector on branch 370 shows them; the panel has no `inspect` at all, so it shows none of them.
- `recap` on the PC app: branch 370 only. On the panel: branch 254 only. The PC app on main doesn't send `last_seen_tick`.
- `history` and `news` on the PC app: branch 370 only; on the panel: branch 292 only.
- `graves`, `health`, `kin` and `village_empty` (merged in the contract on main with #358): neither the PC app nor the panel on main reads any of them (grep of `sim/client/*.gd` and `panel/*.mjs` on main). The panel shows `graves`, `health` and `village_empty` on branch 292; the PC app shows `graves`, `health` and `kin` on branch 370.

---

## Not found

Things looked for in the design, decisions, issues, code and infra, and not there:

- A design section called "Machines" or "Live". Decisions 0036 and 0037 point to `design: Machines` and `design: Live`; `docs/design.md` has "Servers on the DL360" and no "Live" heading.
- Any code for: the `negotiate` and `protest` answers, a village-wide favor score, a fear value that changes, skills, rumors, villagers naming places (decision 0026 puts them in Phases 5 and 6), deals and promises tracked, hot reload, a debug console, an event log, a stats dashboard, model routing to a desktop GPU, a kill switch, time skip.
- Any code that reads `content/eras/` (only the test `tests/content/validate_content.py` does).
- An open issue for Phase 10 (only the Status issue #92), Phase 11 (going live), Phase 12 (more villages), sound and music, the Phase 8.5 pieces (leader, laws, festivals, crime, money: only a list in #337), Phase 9's models in the game (only #323, #375, #371, #305), the optimization research (decision 0048), time capsules and the divine typo and the far shore split (decision 0046 "belong to a later phase"), the school idea (design: "it comes through the request board"), doctors and medicine (decision 0041 "Later"), settlers leaving the island.
- A live-world deploy, backup or restore script or unit. `infra/` has only staging ones (`deploy-staging.sh`, `auto-deploy-staging.sh`, `backup-staging.sh`, `restore-staging.sh`).
- A decision file for the courting rules set on #289 (age gap 15, courting from 18) and for lead's "ready" rules on #372 (the god's building first), and for the approved notes on #346 and #348 (animals as numbers in a pen; owned things as rows). They are on the issues only. Decisions 0050 and 0051 do record the meat and newcomers answers.
- `tests/art/` (lead's comment on #375 says a test there checks the art-bible rules) and `docs/pc-playtest.md` (#371); `docs/playtest.md` exists instead.
- The look test branch `323-look-test` was not read (it is on the remote only; the artist works there).
- The real-model runs that several branches wait for (courting, news, drift, plain talk, talk topics, idea picking a tech): reported as "not run yet" on their issues.
- Any message or doc saying how a villager's "dream" or "omen" is told to the brain beyond #329's line ("reaches the brain as one memory line").
- A `question` issue: none of the 69 open issues has that label.
