# How the whole game fits together

Written by lead in the night of 2026-12-22, on Graeson's ask: "plan out how the full game will go together and work. like since we have all these components i'm tasking you to plan how everything fits together."

**What this is.** One picture of the finished game, then the rules that keep its parts from fighting. It's based on an inventory of all 106 systems, built or planned (`docs/plans/inventory.md`). The design and the decisions win over this page. How the art becomes the world is in `docs/plans/art-in-the-world.md`.

**How to read it.** The first two sections are for anyone. The rest is for whoever builds. Points marked **(his call)** wait for Graeson. Numbers marked *estimate* are worked out here, not measured.

## The game in one page

An island in the sea. Three families wash ashore with a broken boat and a few crates. They look for food, sleep under a sail, and build the first house. From then on the village lives by itself, day and night, whether he looks or not.

**A day** (6 real hours when nobody watches, 2 with the app open). In the morning everyone makes a plan. Rules hand out the work: who fishes, who builds, who tends the field. People eat, talk, get hurt, help each other. At dusk they drift to the well. At night the brain writes the day's news, and each of them thinks about how it went.

**A season** (10 days). Planting, tending, harvest, or living off the stores. Everyone gets a year older. Weather, rats and sickness make some seasons hard. A boat may bring a stranger.

**A year** (40 days, about 10 real days unwatched). Weddings, births, a funeral. The village learns a new tech or two. A family gains a name for being generous, or for quarrelling. Someone is trusted enough to lead.

**A generation** (about 25 seasons, because people get a year older each season: some two real months unwatched). The children of the first families run the village now. They tell stories about what the god did. The houses are straighter, the roofs have tiles, and one day the village lights lamps for a festival, because a new age has begun.

### What he does in it

| When | What |
| --- | --- |
| A minute, on the phone | reads the news and a letter, answers a request |
| Ten minutes | drops in on someone for a chat, sends rain, settles a quarrel |
| An evening, on the PC | flies through the village, orders a building, follows a family, turns up the speed |
| Away for a week | nothing breaks. "While you were away" tells him what he missed |

**The one loop under all of it:** needs and events make people want things → they work, build, ask or quarrel → the village changes → he notices, and helps, orders, punishes or lets it be → they remember what he did, and it changes how much they trust him → that changes what they do next.

## Who does what

| Part | Its job | Never does |
| --- | --- | --- |
| **Sim** (Godot, headless) | owns the world. All rules, all numbers, every save | waits for the brain |
| **Brain** (Python and the model) | turns moments into choices and words, and keeps memories | changes the world. It only picks from a menu |
| **PC app** | the 3D world, the full view, all commands | keeps a truth of its own |
| **Phone panel** | the same world as cards, a map, letters and chats | anything the PC app must do first |
| **Alert watcher** | turns a few events into pushes | wakes the world up |

The sim must be able to run a whole year with the brain switched off. People then live by routine: no talks, no letters, no news, and nobody new falls in love, because courting comes from their plans. A brain that's gone for long is an alert (#386), not a way to play. That stays a test.

## What happens in which order

Every tick (one game minute) runs the same list. Its order matters, because what comes later sees what came before. Today it's the list in `World.step()`. New systems take these places:

1. **What the god did** since the last tick: orders, powers, answers. Applied first, so everyone reacts to the same world.
2. **The sky:** weather and temperature (#344). Everything below reads it: fields, paths, warmth, evenings.
3. **People move and act** (entities).
4. **Lives:** ageing, deaths, courting, households, births, arrivals by boat (#356).
5. **Goods:** stores, rats, fields, animals (#346), overuse, thirst and wells (#350).
6. **Building:** the god's first, then their own.
7. **The board:** requests, letters (#333).
8. **Routine:** who does what next.
9. **The village as a whole:** techs, then the era (#312), reputation, feuds, guilds, taboos, leader, laws, money.
10. **Bodies:** tiredness, accidents, sickness, habits.
11. **Midnight:** the news, and the daily part of each system above.

### What runs when

Read from the code on the builder's newest branch. **Bold** is planned.

| When | What |
| --- | --- |
| Every tick | moving, needs, choosing what to do, the work itself, counting minutes worked and slept, trade practice, births that are due |
| Every hour | autosave, tech points, healers' rounds, moving house, the board's deadlines, care that counts for reputations and feuds, quarrels flaring up, **weather changes** |
| 00:00 | crops, regrowth and overuse, spoiled food, rats, new pregnancies, the news of the day, **animals, wells, worn paths fading, debts** |
| 06:00, waking up | morning plans (thoughts), tiredness, sickness spreading, habits, reputations, feuds beginning and ending, their own building projects |
| 08:00 to 16:00 | jobs are handed out at 08:00, the meal is at 12:00, each adult's one chance of an accident lies in between |
| 19:00 to 21:30 | evenings at the well, **lamps at 21:30** |
| 22:00 | bed, and the evening reflections (thoughts) |
| Every season | everyone a year older, planting or harvest or winter, **a boat, perhaps; a leader's standing** |
| Once an era | **the festival, new names for things, a new look** |

### Three rules for everything new

- **Daily work is a function of its own,** `midnight(world)` or `morning(world)`, called from one list whose order is written down. Today each system checks the clock itself. It keeps ticks cheap. A time skip (phase 10) can use it too, but needs more: most daily parts add up minutes that were counted before, so a skip also has to guess a normal day for each person.
- **Work is spread out.** Nothing loops over every pair of people every tick.
- **Chance comes from the world's seed,** so a test world repeats itself.

## Who owns what

Most bugs between systems come from two of them changing the same thing. Each piece of state has one owner, and everyone else asks it.

| State | Owner | Others who want to change it |
| --- | --- | --- |
| Goods | `stores` | gifts, rats, debts and coins move goods, and never make a number up. Made = stored + carried + in use + used, always |
| Health | the inspector already shows one word for it. That ranking (starving, ill, injured, sick, well) moves out of the client messages into one place | sickness, accidents, cold, punishments, blessings |
| Trust and fear | `pushback` | every power, answer, letter and sentence calls one function with a reason |
| How people feel about each other | `relationships` | talks, feuds, debts, sentences, marriages |
| Who works as what | `jobs`. Order of say: the god, a sentence, their trade, then need | guilds only shift which trade someone picks |
| The weather | `weather`, one state for natural and god-made | powers set it, nothing else does |
| The ground | `ground` (new, see below) | terraforming, floods, worn paths |
| What the village can make | `techs` | eras only read it |

## Two missing pieces that hold it together

The inventory found 18 places where two systems touch and nobody has said how, and 21 things a player should see that no message carries. Most of them come down to two pieces the game doesn't have yet.

### 1. Happenings: one way to say "this happened"

Today an event is a chronicle line, a memory and sometimes a history entry, written in many files. Eras, arrivals, omens, sounds, alerts and taboos would each add their own way. Instead, one call:

`happen(kind, text, where, who, cause)`

- **kind** is a data file: whether it's kept for good, how strongly people remember it, who hears of it (whoever is near, the family, everyone), and whether it may be a push.
- **where and who** let the app show it at the right spot and play a sound.
- **cause** is `god`, `nature`, a person, or `unknown`. A storm he sent and a storm that came by itself have the same effect and a different cause.

The world's signals stay for logic (a death frees a bed). Happenings are only for telling. The text is written in the code, because names and plurals need it, and who hears of it is one of a few fixed words.

One list then feeds everything: the chronicle, history, memories, news, pushes, sounds, the little scenes in the app, and what a taboo or a feud can blame. A new kind of event becomes a data file instead of code in six places.

### 2. The ground: one grid under the island

The island is flat, but floods want low fields, terraforming wants hills, the art wants soft slopes, and paths should wear in where people walk. One grid of 2 by 2 metres over the island (60 by 60 cells) holds for each cell:

- its **height**, soft hills made from the world's seed, and flat enough around the well to build on
- how **trodden** it is: a little more with each walk across it, slowly less over the seasons. A walk counts its cells once, from its route, so it's the same when nobody watches. It only shows: walking on a path isn't faster
- whether it's **water**

People still walk on a flat map, so nothing in the path finder changes. The app lifts everything to the right height. Floods hit the low cells, new paths appear by themselves, and terraforming changes cells. All of it is whole numbers, so saves stay exact. The ground under a building is levelled when its site starts. A client gets all of it when it connects, and later only the cells that changed. This is the design note that #331 asks for, only earlier, because weather, floods and the art need it first.

## The gaps, settled

Lead's calls, by the inventory's numbers. Each goes into its issue.

| # | Where two things touch | What happens |
| --- | --- | --- |
| 2.1 | flood and field | the lowest cells of the ground flood. Fields stay close to the middle, and a new world is checked for enough higher ground there |
| 2.2 | a law or taboo and his order | he wins. Breaking a village rule for him is one more cost in the pushback score, so they may grumble, or ask to be let off |
| 2.3 | more villages, one brain | one world, one sim, one brain. Each thought carries its village. Order: him, then the village he's looking at, then the others in turn |
| 2.4 | live chat and the queue | a chat answer ranks like a command. One chat at a time, and it doesn't use one of the 20 places, so nobody loses their morning plan |
| 2.5 | waking someone to chat | it counts as lost sleep. Children under 6 don't chat; the app shows what they're doing instead |
| 2.6 | powers, help, blame | rain in a drought is help in an emergency, so nobody gets spoiled. Taboos blame what a person did just before, never him |
| 2.7 | funeral, wedding and festival on one day | funeral in the morning, then the festival, and the wedding waits a day. In a famine, festivals wait and an era still changes |
| 2.8 | boats and the cap of 30 | boats count. No boat at the cap |
| 2.9 | boats without the boat tech | strangers come from elsewhere, so the village doesn't need the tech. Leaving does |
| 2.10 | who owns a gift | dropped at a spot, it's the village's. Given to a person, it's theirs, and counts as help to that family |
| 2.11 | "another family's field" | fields belong to the village. Whoever tended it this year is the one who's angry |
| 2.12 | several wells | the first well stays the middle of the village. New ones are only for water |
| 2.13 | supporting a leader | a button and a command, not a power. It moves trust a little, both ways |
| 2.14 | a sentence of extra work | same limits as work for a debt: a few days a season, never for children. He can pardon |
| 2.15 | pushes | one table: births, weddings, deaths, arrivals: at most one an hour, held at night. An era change: at once. Letters: one a day, held at night |
| 2.16 | skipping time | see the first rule under "Three rules for everything new". Phase 10 plans the rest |
| 2.17 | how the live world starts | a start is a data folder: `village` (today's) and `shipwreck`. The wreck is a place to sleep and a store, and it's taken apart for wood |
| 2.18 | what picks a building's look | the era picks the set. Inside it, techs: straighter frames with `timber_framing`, stone with `masonry`, tiles with `roof_tiles`. Old houses change only when they're repaired, so you can see a village's age |

## The thought budget

One model does all the thinking, so this decides how big the world can get. Measured: about 26 seconds for a big thought on the live server.

| Speed | A game day lasts | Big thoughts that fit (*estimate*) | A village of 30 needs (*estimate*) |
| --- | --- | --- | --- |
| Nobody watching | 6 hours | about 830 | about 80 |
| App open | 2 hours | about 275 | about 80 |
| Fast | 19 minutes | about 44 | about 80, so talks and reflections get dropped |

The 80: a plan and a reflection for each of about 25 thinkers, some 20 talks, a few scholars' ideas, the news and a few letters.

- **One village fits, but not all at once.** Everyone asks for a plan at 06:00, and the queue holds 20, so with 25 thinkers some would lose theirs every day. They'll plan during the night instead (#391). Then there's room for livelier people: more talks, longer chats.
- **Unwatched, the model could carry about 8 to 10 such villages** (*estimate*). With the app open it's about 3. That's why villages he isn't looking at should think less, and why the optimization research comes before phase 12.
- **Every new feature says what it costs.** Rules first. A thought only where someone's choice or words matter. Leader's speech, chat and letters are the only new ones up to phase 9.

## Saves, and changing a living world

- Once live, the world is never reset. Every change to the save brings its migration and an old-save test, as now.
- New content must be fine in an old world: a new item starts at zero, a new rule starts gently and not with a famine.
- Each new rule has an off switch in the config, so one that goes wrong can be turned off without a new release.
- The live server gets a change only after it ran on staging. A backup is made first, and the old version can be put back.

**Must exist before going live, and has no issue yet:** the live deploy with rollback, hourly and off-machine backups with a tested restore, health alerts, the freeze switch in the panel, and a rehearsal on staging that starts from the shore and runs for a month.

## What a player sees, and which message brings it

The 21 gaps, grouped so that they become a few contracts instead of 21:

| Contract | Brings | Needed by |
| --- | --- | --- |
| **sky** | weather, temperature | #344 |
| **houses** (done, #341) | lit hearth, lit lamp | #341 |
| **happenings** | arrivals, eras, guilds, feuds, omens, finds on the beach, sounds, small scenes | #312, #343, #356, #329, sound |
| **ground** | heights, worn paths, water | #345, #331, art |
| **doing** | what each person is doing as one of about 20 fixed words, and what they carry, so the app can pick an animation | art |
| **looks** | skin and hair, passed from parents to children | art |
| **animals** | how many, where, loose or not | #346, #347 |
| **powers** | the menu, a spot or a person, and the result | #326, #334 |
| **talks with him** | chat lines, letters, read or not | #332, #333, #334 |
| **society** | leader, laws, sentences, prices | phase 8.5 |
| **years** | population, food and trust per season, for graphs | stats page |

## The order of work

1. **Merge the stack,** cut at lamp oil (#341). Nothing new goes on top until its 23 branches are in main: weddings, births, news, alerts, fields, self-building, trades, techs and the Living world pieces that are ready.
2. **Happenings,** right after the stack, before eras, boats and omens each invent their own.
3. **Plans at night** (#391), and `doing` and `carrying` for the art (#382), which is small.
4. **Sky, then ground** (#344, then the grid), then floods and mud (#345).
5. The rest of Living world (taboos, tides, animals, boats), with its check at 15 and at 30 people.
6. **Powers and talking,** then **Eras,** then **Society.**
7. **The art comes in alongside:** first buildings, then people, then seasons and weather. See the other page.
8. **The live-server work** starts during Society, so the rehearsal can run for a month while the last art is made.
9. **Optimization research** now, on paper. It decides how phase 12 looks.

## For Graeson

Four things here are game design, so they're his:

1. **The first night (his call).** Where do they sleep before the first house? Lead's pick: under a sail at the wreck, which is a poor bed and a small store, and which they later take apart. The other ways: no shelter at all, so the first days are hard and someone may fall ill, or one ready-made hut on the island.
2. **How big one village gets (his call).** Now births stop at 30. Lead's pick: 30 until the first real months are played, then more as techs allow (wells, bigger fields, stone houses). Or 30 for good, with new villages for growth. Or a bigger number from the start.
3. **Bargaining (his call).** The design lets people answer an order with a counter-offer ("I'll do it if..."). It has no phase. Lead's pick: put it in Society, where the leader bargains for the village. Or with the live chat, for anyone. Or drop it.
4. **How fast the world runs while he's away (his call, #392).** Decision 0045's 2 and 4.5 months to the next eras only hold at normal speed. Unwatched, the world runs three times slower, so they'd take about 6 months and more than a year. Lead's pick: the live world always runs at normal speed.
