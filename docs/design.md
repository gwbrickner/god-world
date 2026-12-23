# God world design doc

Exported from the Claude Doc on 2026-12-20. The Claude Doc is the source of truth; ask Graeson before diverging from it.

## Vision

A persistent 3D world of little people who live on their own around the clock, run by a local AI on the homelab. You’re their god: you tell them what to do, give them what they ask for, and watch them grow from a medieval village into later eras over generations. No worship, just a god who delivers.

It should feel real. People have needs, jobs, friends, grudges and families, and the world keeps going when nobody is watching.

Full list of feature ideas: see the Feature catalog section below.

## Locked decisions

These are settled as of the first planning session.

| Area | Decision |
| --- | --- |
| Engine | Godot 4 |
| Where the world runs | Headless on the DL360, always on, whether or not the PC is on |
| AI | Local LLM on the server, CPU-only to start (64 GB RAM) |
| Normal speed | 1 game day = about 2 real hours |
| Speed while nobody is connected | Normal, for the live world (decision 0054). Slower on staging and test worlds |
| Fast-forward | Yes, for long projects and moving between eras |
| Calendar | Short years: 4 seasons x 10 days |
| Life cycle | Full generations: aging, kids, death |
| Starting population | 8 villagers in 3 families |
| Population cap | 30 in a village at first. Techs like wells, better fields and stone houses make room for more (decision 0054) |
| Map | One island to start, a bigger continent with several villages later |
| New villages | Settlers decide on their own when to leave and found one |
| Villages | Each one can be addressed on its own and shown more or less favor |
| Danger | Medium: people can die, but disasters are survivable and give warning |
| Evolution | Tech tree in data files, plus villager inventions through the request board |
| Starting era | Medieval |
| Art style | Cozy low-poly storybook island in bold colours that change with the seasons, and a parchment panel, built to look like a real game, not AI-made (`docs/art-bible.md`, decisions 0044 and 0047) |
| The god | Villagers know you exist |
| God powers | Unlimited, with no energy or cooldowns |
| Free will | Villagers can push back on commands, and you can punish them for it |
| Punishment ceiling | Can kill, but only in extreme cases |
| Rewind | None. Every choice is permanent |
| Content | Data files, not hardcoded |
| Viewers | 3D app on the PC, plus a phone and web panel |
| Dev help | Claude Code (2 Pro subscriptions), Gemini as a second opinion |

## Architecture

```
DL360 server (always on)
  [World sim (Godot, headless)] <-> [Brain service (Python)] <-> [Local LLM (llama.cpp)]
        ^                                 ^                              :
        | live world + commands           | API over Tailscale           : when PC is on
  [PC 3D app (Godot)]             [Phone and web panel]          [Desktop GPU (optional)]
```

Godot runs the world headless on the server. The brain service decides when a villager thinks, asks the local model, and hands the chosen action back to the sim to carry out.

## Time and simulation

The world simulation lives on the server and never stops. The PC app and phone panel only watch it and send commands, so turning the PC off changes nothing except the speed.

### Speeds

| Mode | 1 game day takes | When it’s used |
| --- | --- | --- |
| Idle | about 6 real hours (to tune) | Staging and test worlds with nobody connected. The live world stays at normal (decision 0054) |
| Normal | 2 real hours | You’re watching or playing |
| Fast-forward | 10 to 30 real minutes | Long build projects, waiting out a winter |
| Time skip | seconds | Jumping years ahead, era transitions |

Proposed calendar: short years of 4 seasons x 10 days. At normal speed a year is about 80 real hours, so a 60-year life takes months of real time instead of decades, and fast-forward makes generations pass in weeks. Villagers age a year every season, four times as fast as the calendar, so a whole childhood (0 to 16) takes about 13 real days at normal speed (decision 0039).

### The thought budget

The LLM produces a fixed number of thoughts per real minute no matter how fast the game runs. Rough guess for a 4B model on the DL360’s CPU: 2 to 4 thoughts a minute, to be measured in phase 3. At normal speed that’s roughly 240 to 480 thoughts per game day, or about 12 to 24 per villager with 20 villagers.

Faster speeds mean fewer thoughts per game day, so villagers lean harder on routines. That’s the trade-off that makes fast-forward work instead of breaking.

### Detail levels

1. **Full:** near the camera. Real pathfinding, animations and conversations.
2. **Light:** off camera or nobody watching. Villagers hop between places and tasks finish on timers.
3. **Abstract:** time skip. Whole days are computed as summaries (“Ana worked the mill: +40 flour, closer with Tom”), and the AI writes a short chronicle afterward.

The sim runs on a fixed tick (1 tick = 1 game minute) and saves to SQLite every few game hours, so a crash or reboot loses almost nothing. Backups are only for crashes and hardware failures. There’s no rewind, so every choice in the world is permanent.

## Villagers

Every villager is a game object with stats the engine runs every tick, plus a mind the AI drives occasionally.

- **Needs:** hunger, rest, warmth, safety, social and purpose. These drive minute-to-minute behavior through utility scoring, with no AI call needed.
- **Personality:** a few trait sliders (brave or cautious, lazy or driven, kind or greedy, curious or set in their ways), plus a short backstory the AI writes at birth.
- **Skills:** farming, building, crafting, cooking, research and more. They improve with practice, and kids learn from parents and teachers.
- **Memory:** an event log in SQLite. The AI condenses it into short reflections each evening, and old memories fade unless they mattered.
- **Relationships:** a score for each pair of villagers, giving friendships, rivalries and marriages.
- **Life cycle:** child (learns, can’t work), adult, elder, death. Kids inherit a mix of their parents’ traits and a head start on family skills. Notable lives go into the village chronicle.

Starting population is 8 villagers in 3 families. The cap is 30 at first. It's set by food and the thought budget, and grows with techs (decision 0054).

## The AI brain

The core rule: the AI chooses, the game executes. The model returns JSON that picks an action from a menu the game builds out of the data files. The game checks it, and anything invalid falls back to the villager’s routine. A small model can’t break the world this way.

### When a villager thinks

Thoughts go into a priority queue, highest first:

1. You gave a command.
2. Emergency: a need the routine can’t fix, like no food left in the stores.
3. Something big happened: a death, a birth, a fire, a new building.
4. Morning plan for the day.
5. Meeting someone worth talking to.
6. Evening reflection on the day’s memories.

When the queue backs up, low-priority thoughts get dropped and villagers run their routines.

### Three jobs for the model

- **Interpreter:** turns your typed command into a structured project or set of orders.
- **Villager mind:** one villager’s plan, decision or line of dialogue.
- **Chronicler:** writes the daily village news and the history of notable events.

### Model choice

Start with a small tool-calling model such as Qwen3.5 4B or Gemma 4 E4B, served by llama.cpp or Ollama on the DL360 ([CPU model roundup](https://www.popularai.org/p/best-cpu-only-local-llm-2026)). Force valid output with a JSON schema or grammar so every reply parses.

Optional boost: when the desktop is on, the brain service can send the interpreter’s work to its RTX 4060 Ti (8 GB) for faster answers, then fall back to the server when it’s off.

## Being the god

You have two kinds of power: commands the villagers carry out, and direct powers that just happen.

- **Commands:** type in plain words (“build a bakery near the well”). The interpreter shows the plan it understood, like “3 builders, 40 wood, 20 stone, about 2 game days,” and you confirm. A command can target the whole village, a group or one person.
- **Direct powers:** no AI needed and instant. Drop resources, change the weather, place an object, leave a gift.
- **Request board:** villagers post what they need when they’re stuck (“we’re freezing every winter”), with who asked, why, and how many agree. You can grant it if it already exists in the data files, deny it, or mark it **build it**. That sends it to a dev backlog, you make the content with Claude Code, the new data file loads, and the villagers who asked get told.
- **Village news:** the chronicler’s daily summary of births, deaths, finished projects, fights and discoveries.

### Where you control it from

- **PC 3D app:** free camera, click a villager to see their needs, thoughts and memories, place things in the world.
- **Phone and web panel:** commands, request board, news feed, speed controls and a simple 2D map. Reached over Tailscale.

## Trust, fear and free will

Villagers know you exist, so every one of them has a relationship with you. Two numbers drive it: **trust** (do they believe you have their back) and **fear** (do they worry you’ll punish them). Each village also has a **favor** score for how much attention and help you’ve given it compared to the others.

### Pushback

When a command clashes with a villager’s needs, values or safety, they don’t just obey. How they respond depends on personality, trust, fear, and how unreasonable the order is.

| Response | When it happens | Effect |
| --- | --- | --- |
| Comply | Reasonable order, or high trust | Does it, no mood change |
| Comply grudgingly | Order costs them, but fear or trust is high enough | Works slower, mood drops, remembers it |
| Negotiate | Order costs the village and the leader thinks you’ll deal | The leader posts a counter-offer to the request board (“we’ll build it if you end the drought”). Comes with Society (decision 0054) |
| Refuse | Order is dangerous or unfair, low fear | Doesn’t do it, and may tell others why |
| Protest | Enough villagers refuse the same order | Village-wide stoppage until you answer |

### Punishment

Punishments escalate, and every villager who sees one remembers it.

1. **Warning:** your voice or an omen in the sky.
2. **Withholding:** no gifts and no answered requests for a while.
3. **Hardship:** storms over their fields, blighted crops, broken tools.
4. **Sign:** lightning strikes right next to them, a near miss everyone sees.
5. **Severe:** a villager can be killed, but only as a last resort for extreme defiance, after the rest of the ladder has failed. Every death becomes part of the village’s history.

### What it does to the village

- **High fear:** more obedience in the short term, but lower happiness, fewer inventions, secrets kept from you, and some villagers leave.
- **High trust:** more voluntary help, more inventions, villagers talk to you more and ask for bigger things.
- **Uneven favor:** villages notice who you favor. The favored one gets confident; the others get jealous, which can sour trade or start rivalries.

Trust grows when you keep promises, grant fair requests and treat people evenly. It drops when you ignore warnings, break deals or punish unfairly. How you talk to a villager moves it a little too, up or down, at most once a day (decision 0061).

## Danger

Medium danger means people can die and things can go badly, but a village you look after should grow on average. Danger is what gives requests and help their weight.

| Threat | Examples | What softens it |
| --- | --- | --- |
| Seasons | Harsh winters, droughts, food running short | Storage, farming techs, your gifts |
| Disease | Outbreaks that spread through contact | Herbalists, later medicine techs, quarantine |
| Accidents | Falls during construction, house fires | Skill, safer building techs, wells for fires |
| Wildlife | Wolves and boars at night, early on | Fences, hunters, lit paths |
| Conflict | Fights between villagers, later raids and wars between villages | Leaders, laws, diplomacy, your favor |
| Disasters | Storms, floods, a bad harvest year | Warning signs, your intervention |

Guardrails:

- Most disasters come with warning signs villagers notice and bring to you, so there’s a chance to step in.
- No single event wipes out a village unless repeated warnings were ignored.
- Death rates get tuned so a cared-for population grows over time.

## The continent

The game starts on one island and opens up once the villagers can get off it.

1. **Island era:** one village, small map, everything in full detail.
2. **Crowding and boats:** once the island fills up and boatbuilding is known, settlers decide for themselves when to set out, usually led by restless or ambitious villagers.

   Travel should be hard: trips across water or between villages need things (boats, supplies, the right tech) and carry real risk, rather than being free hops (Graeson, 2026-12-21).

3. **Exploration:** the continent is hidden under fog and gets revealed as people explore.
4. **New villages:** each settlement gets its own name, leader, culture traits, tech pace and favor with you.
5. **Between villages:** trade routes, marriages across villages, rivalries, and eventually wars.

You can talk to everyone, one village, a group, or a single person. Villages you’re not watching run at the light or abstract detail level, so the thought budget goes to wherever you’re looking.

## Eras and evolution

The village starts medieval and moves forward through a tech tree, with villager inventions filling the gaps. Planned eras: Medieval, Renaissance, Industrial, Modern, and maybe beyond.

### Tech tree

Each tech is a data file with prerequisites, a skill it needs, materials, and what it unlocks (buildings, items, actions). Villagers make progress three ways:

- Experience from doing related work
- Dedicated researchers, once the village can spare them
- Pressure from needs, so a hungry village figures out crop rotation faster

### Inventions

When a curious villager hits a problem nothing they know solves, the AI can pitch an idea. If it’s close to a tech in the tree, it counts as progress on that tech. If nothing matches, it lands on your request board (“Mira thinks wind could turn the grindstone”), and you decide whether to build it.

### Moving to a new era

Once enough key techs are known, the era flips. Building styles, clothes and tools swap to the new era’s assets, and the AI’s prompts update so villagers talk and think like people of that time.

No skipping ahead: no factories without metalworking. Optional mechanic: knowledge can be lost if the only person who knows it dies before teaching anyone.

## Data files

All content is JSON in a `content/` folder in Git. The server loads it at startup and can hot-reload it, and the AI’s action menu is generated from these files, so adding a file means villagers can use the new thing right away.

File types: items, buildings, actions, techs, eras, needs, traits and events.

Example building:

```json
{
  "id": "bakery",
  "era": "medieval",
  "requires_tech": ["milling"],
  "cost": { "wood": 40, "stone": 20 },
  "build_hours": 30,
  "workers": 2,
  "provides_actions": ["bake_bread"],
  "model": "res://models/medieval/bakery.glb"
}
```

Example action:

```json
{
  "id": "bake_bread",
  "inputs": { "flour": 2 },
  "outputs": { "bread": 3 },
  "skill": "cooking",
  "minutes": 90,
  "llm_hint": "Bake bread at a bakery"
}
```

The `llm_hint` is the one line the AI sees for that action, which keeps prompts short.

## Build phases

Each phase ends with something you can actually watch run. Save and load exist from phase 1 on.

1. **Foundations:** Godot project, headless server build in a Proxmox VM on the DL360, PC client connects to it. Flat island, 8 capsule villagers in 3 families walking around with needs. No AI yet.
   - Done when: villagers keep living after you close the client and are where you’d expect when you reopen it.
2. **Time:** tick clock, idle, normal and fast-forward speeds, light detail level.
   - Done when: a full game day passes at each speed without anything breaking.
3. **Brain hookup:** Python brain service, llama.cpp, the command box and the interpreter.
   - Done when: “everyone go to the well” works, and thoughts per minute are measured.
4. **Minds:** thought queue, daily plans, memory and reflections, villagers talking to each other.
   - Done when: on staging with the real model, over 3 game days every villager plans and follows the plan, talks leave summaries, evenings bring reflections, the inspector shows minds, an unreasonable order gets pushback, and thoughts stay within budget (decision 0025).
5. **Economy and building:** resources, gathering, data-driven buildings and construction projects.
   - Scope (decision 0028): wood, stone, clay, food, fibre and ore at spots that regrow slowly; food is eaten from the store, and an empty store sends villagers foraging; jobs by rule with Graeson's override; work hours; slower walking; house, storehouse, drying rack and workshop as projects, which villagers can also propose for Graeson to approve; the workshop makes tools.
   - Done when: over 7 game days on staging with the real model, everyone works their hours, stock rises and falls without going wrong, food runs low once and they forage, regrowth shows, an ordered building gets built and a villager proposal reaches Graeson (decision 0028).
6. **Request board and phone panel**, plus scholars and thinking by personality (decision 0034), the "while you were away" recap and a simple 2D map. The panel has a cozy game look from the start (decision 0035).
7. **Life cycle:** aging, families, births, deaths, the chronicle. Then **Living world** (phase 7.5, decision 0046): tiredness, sickness, rats, reputations and feuds, then weather, animals and family belongings, all run by rules. Then **Powers and talking** (phase 7.6, decision 0048): gifts, weather control, omens, punishments and terraforming, plus live chats with one villager and letters from them.
8. **Eras:** tech tree (about 30 Medieval techs), inventions that can become new techs, and the first era change from Medieval to Renaissance, automatic and celebrated (decision 0045). Pace: about 2 real months to the Renaissance and 4.5 to Modern. Then **Society** (phase 8.5, decision 0048): leaders, laws, festivals, crime and money.
9. **Art and sound:** the art bible first (`docs/art-bible.md`), then free low-poly packs (Kenney, Quaternius) recoloured to its palette and AI-made models that follow it, plus day and night, seasons and weather. Nature and village sounds, soft music, and made-up voices when zoomed in. Art starts early, next to the other phases (decision 0048).
10. **Time skip:** abstract simulation for jumping years ahead. Not needed for going live, so its place is decided later.
11. **Going live:** the permanent world starts on the live server. The three families wash ashore on an empty island (decision 0048).
12. **More villages:** boats, settlers and the continent, as the first big update to the live world. How big depends on the optimization research.

## Open questions

Nothing open right now. Every design question so far is settled in Locked decisions.

## Sources

- [Best CPU-only local LLMs in 2026](https://www.popularai.org/p/best-cpu-only-local-llm-2026), Popular AI

# Feature catalog

Every feature idea so far, sorted by area. **Core** = needed for the first playable island, **Planned** = part of the build phases, **Someday** = cool if there’s time. Change any priority from its dropdown.

### World and nature

| Feature | What it does | Priority |
| --- | --- | --- |
| Day and night | Villagers sleep, lamps come on, nights are more dangerous | Core |
| Farming | Fields, planting, harvest, soil that wears out without crop rotation | Core |
| Seasons | 10-day seasons change crops, weather, clothes and mood | Planned |
| Weather | Rain, snow, storms and drought that hit farming and travel | Planned |
| Finite resources | Forests regrow slowly, mines run dry, overuse has consequences | Planned |
| Animals | Wild animals to hunt or fear, plus chickens, sheep and cows to raise | Planned |
| Living terrain | Paths wear in where people walk, land gets cleared, rivers flood | Planned |
| Fire spread | Fires jump between wooden buildings until someone fights them | Planned |

### Villager life

| Feature | What it does | Priority |
| --- | --- | --- |
| Needs and mood | Hunger, rest, warmth, safety, social and purpose add up to a mood | Core |
| Jobs | Farmer, builder, woodcutter, cook and more, picked by skill and preference or assigned by you | Core |
| Scholars | A job for thinking up ideas: scholars get a few extra thoughts a day and post inventions to the request board (decision 0034) | Planned |
| Thinking by personality | Curious and driven villagers think more, lazy and set-in-their-ways ones less, within the thought budget (decision 0034) | Planned |
| Daily schedules | A morning plan from the AI, routines for the rest | Core |
| Homes and households | Families share a house, own belongings and fix it up over time | Planned |
| Relationships | Friends, rivals, crushes, marriages | Planned |
| Kids and learning | Kids play, then apprentice under adults and inherit traits | Planned |
| School | A building where kids learn from a teacher, so they grow up with a head start. Best when a villager asks for it: it comes through the request board (Graeson, 2026-12-21) | Idea |
| Aging and death | Elders slow down and pass on, with funerals and graves. An ill elder can sometimes be saved if the god has someone care for them (decision 0041) | Planned |
| Doctors and medicine | A doctor and better medicine with the eras raise the chance to save the ill (Graeson, decision 0041) | Idea |
| Life goals | Each villager has an ambition (master smith, explorer) the AI works toward | Planned |
| Illness and injury | Sick or hurt villagers rest, healers treat them | Planned |
| Quirks | Small habits like humming, superstitions or hoarding | Someday |
| Personality drift | Traits move slowly with what villagers live through, decided by evening reflections (decision 0026) | Planned |

### Society and culture

| Feature | What it does | Priority |
| --- | --- | --- |
| Leaders | Each village picks an elder or chief who speaks to you for the village | Planned |
| Economy | Barter first, coins later, prices that follow supply | Planned |
| Festivals | Harvest feasts and celebrations of your gifts | Planned |
| Laws | Villagers make their own rules (“no cutting trees by the well”) and enforce them | Planned |
| Crime and justice | Theft and fights, handled by the village before you ever step in | Planned |
| Traditions | Repeated habits become customs (“we always feast after the first snow”) | Someday |
| Stories and songs | The AI writes village tales about past events, including about you | Someday |
| Factions | Groups with shared views, like loyal followers versus skeptics of their god | Planned |
| Rumors | What villagers know spreads through talks and can change on the way (decision 0026) | Planned |

### God powers

| Feature | What it does | Priority |
| --- | --- | --- |
| Commands | Typed orders, read back by the interpreter for you to confirm | Core |
| Gifts | Drop food, materials or tools anywhere | Core |
| Weather control | Bring rain, clear skies or calm a storm | Planned |
| Blessings | Boost a harvest, heal someone sick, speed up a project | Planned |
| Punishments | The escalating ladder from warning to severe | Planned |
| Omens and dreams | Lights in the sky, or a dream sent to one villager | Planned |
| Terraforming | Raise land, carve rivers, plant forests | Planned |
| Avatar mode | Walk among them in third person as a disguised traveler | Someday |
| Favor | Powers are free. Each village tracks how much help it gets, and people react to too much of it and to favorites (decision 0048, replaces 0026's cost) | Planned |

### Talking with your people

| Feature | What it does | Priority |
| --- | --- | --- |
| Request board | Villagers post needs and inventions with who asked, why and how many agree | Core |
| Speak to everyone | An announcement every villager hears and reacts to | Core |
| Talk to one villager | A one-on-one chat where they answer in character, from their memories | Planned |
| Village news | The chronicler’s daily summary | Planned |
| Deals and promises | Agreements you make are tracked, and breaking one costs trust | Planned |
| Phone alerts | Push notifications for urgent requests, births, deaths and disasters | Planned |
| Letters | Villagers, and later their leader, write to you when something is on their mind (decisions 0048, 0049) | Phase 7.6 |
| Petitions with support | Several villagers asking for the same thing show as one request with a count (decision 0026) | Planned |

### Villages and the continent

| Feature | What it does | Priority |
| --- | --- | --- |
| Settler expeditions | Groups decide on their own to leave the crowded island by boat and found new villages | Planned |
| Exploration | The continent starts under fog and gets revealed as people travel | Planned |
| Per-village favor | Each village tracks how much you’ve helped it, and the others notice | Planned |
| Village identity | Each village has its own name, banner colors and culture traits | Planned |
| Trade routes | Caravans and boats moving goods between villages | Planned |
| Diplomacy and war | Alliances, feuds, raids and wars between villages | Planned |
| Migration | Unhappy villagers pack up and move to a village they like better | Planned |
| Place names | Villagers name spots that matter ("Tom's Rock"), shown on the map (decision 0026) | Planned |

### Tech and eras

| Feature | What it does | Priority |
| --- | --- | --- |
| Tech tree | Techs in data files with prerequisites, costs and unlocks | Planned |
| Learning by doing | Related work slowly pushes a tech forward | Planned |
| Researchers | Villagers who study full time once the village can spare them | Planned |
| Inventions | Villagers pitch new ideas, which match a tech or go to your board | Planned |
| Era change | New buildings, clothes and tools swap in when an era turns over | Planned |
| Era-aware AI | Prompts update so villagers think and talk like their era | Planned |
| Books and libraries | Writing knowledge down so it outlives the person who knew it | Someday |
| Lost knowledge | A tech can be forgotten if its only expert dies before teaching | Someday |

### Watching the world

| Feature | What it does | Priority |
| --- | --- | --- |
| Free camera | Fly anywhere over the world in the PC app | Core |
| Villager inspector | Click anyone to see needs, current thought, memories and relationships | Core |
| Phone and web panel | Commands, request board, news and speed controls from anywhere | Planned |
| Stats dashboard | Graphs of population, food, trust and favor over time | Planned |
| Family trees | Browse every bloodline back to the first villagers | Planned |
| Timelapse | Records the village growing, then plays years back in a minute | Someday |
| Photo mode | Hide the UI and frame shots of the village | Someday |
| History book | The chronicle exported as a readable book | Someday |
| While you were away | A recap of what happened since you last looked, from talk summaries and reflections (decision 0026) | Planned |
| Sound and music | Nature and village sounds that match what happens, music that follows season, time and era, and made-up voices when zoomed in (decision 0048) | Planned |

### Under the hood

| Feature | What it does | Priority |
| --- | --- | --- |
| Save, load and backups | Autosaves plus nightly backups of the world database | Core |
| Hot reload | Edit a data file and the running world picks it up | Core |
| Thought monitor | Queue length, thoughts per minute, failed or invalid AI replies | Core |
| Debug console | Spawn things, set stats, force events for testing | Core |
| Event log | Every action recorded so bugs can be traced and replayed | Planned |
| Model routing | Sends AI work to the server CPU or the desktop GPU, whichever is up | Planned |
| Content packs | Drop in a folder of data files to add a whole set of new stuff | Someday |

# Build plan

Claude Code agents build the game on a dev VM on the DL360 and merge their own work once tests pass. A staging world catches bad changes before they reach the live one. Claude handles everything for now, and Gemini picks up its roles once the student plan is approved.

### Who does what

One Claude account plans and guards the architecture, and the other one builds. When one hits its usage window, the other keeps going.

| Who | Role | Does |
| --- | --- | --- |
| Claude account A | Lead | Breaks phases into GitHub issues with acceptance criteria, owns the sim-to-brain contracts and data schemas, keeps CLAUDE.md and the docs current, handles the tricky core work |
| Claude account B | Builder | Picks up issues, works on its own branch, writes tests, opens PRs that auto-merge when green |
| Gemini (once approved) | Jules side tasks | Small separate issues tagged `jules`: data files, tests, panel UI |
| Gemini (once approved) | Reviewer | Reviews PRs that touch the engine or AI brain and comments on risks before they merge |
| Gemini (once approved) | Art and writing | Concept art for the cute low-poly look, villager names, backstories and starting traits |
| You | God and producer | Play it, file bugs and ideas as issues, make design calls, update the design doc |

Until Gemini is approved, account B also writes villager content, and account A does the risk review on engine and AI-brain changes.

### Servers on the DL360

Two new Proxmox VMs keep the agents’ playground away from the world that’s actually alive.

| Machine | Runs | Starting size (tune to what’s free) |
| --- | --- | --- |
| `godworld-dev` VM | Claude Code sessions, Godot headless builds, the test suite, the staging world and its own small LLM | 8 vCPU, 16 GB RAM |
| `godworld-live` VM | The live world sim, brain service, llama.cpp and the phone panel | 10 vCPU, 24 GB RAM |
| Desktop PC | The 3D client, plus the optional GPU model | n/a |

- Both VMs run Ubuntu Server 24.04 LTS and are reached over Tailscale only. The panel isn’t exposed to the internet.
- CPU limits on both VMs keep mailcow, Immich and the websites responsive while the LLM is busy.
- Agents get SSH to the dev VM and a deploy script for staging. Only lead gets a shell on the live VM, under the guardrails in decision 0037; the builder never does.

### Repo layout

One public GitHub monorepo, `gwbrickner/god-world` (decision 0023), so every agent sees the whole picture.

```
god-world/
  CLAUDE.md          shared rules and context for every agent
  docs/
    design.md        exported copy of this design doc
    contracts/       sim-to-brain API and message schemas (lead only)
    decisions/       one short note per big decision
  sim/               Godot 4 project: world, villagers, server and client builds
  brain/             Python service: thought queue, memory, prompts, LLM calls
  panel/             phone and web panel
  content/           JSON data files: items, buildings, actions, techs, eras
  schemas/           JSON schemas every content file must pass
  tests/             sim soak tests, brain tests, content checks
  infra/             VM setup, systemd units, deploy and backup scripts
```

### How a change ships

Every change takes the same road from issue to live world. A failure at any step sends it back to the builder with the error attached.

1. **Issue:** the lead opens it with acceptance criteria and a label (`engine`, `brain`, `content`, `panel`).
2. **Branch:** the builder works on its own branch, adds tests and opens a PR.
3. **CI:** content checked against the schemas, unit tests, and a headless sim run of 10 fast-forwarded game days with a fake LLM.
4. **Risk review:** `engine` and `brain` PRs get a review comment. A real problem adds a `hold` label, which blocks the merge.
5. **Auto-merge:** green and not on hold, so it goes into main.
6. **Staging:** main deploys to the staging world on its own, which soaks for a couple of real hours at fast-forward with the real LLM.
7. **Live:** each night, if staging ran clean, the live world gets backed up, then updated. If the live health check fails after the update, the code rolls back and the pre-update backup is restored.

### Safety net for auto-merge

With nobody approving merges, the tests are the reviewer. These guardrails make that safe.

- **Branch protection:** nobody, agents included, pushes straight to main. CI has to pass.
- **Invariant tests:** the sim soak checks things that must always be true, like no villager outside the map, no negative resources, the save file loading back identically, and time never going backward.
- **Fake LLM in CI:** a scripted stand-in gives the same answers every run, so tests are repeatable and free. The real model is only tested on staging.
- **Small PRs:** one issue per PR, so a bad change is easy to find and revert. No line-count limit (Graeson, 2026-12-21).
- **Save migrations:** any change to the save format ships with a migration and a test that loads an old save.
- **Backups before every live update:** they exist for bug recovery only. The world itself still has no rewind.
- **Kill switch:** one command on your phone panel freezes live updates until you lift it.

### Rules every agent follows

These go in CLAUDE.md at the repo root so every session, Claude or Gemini, starts from the same context.

1. **Ask, don’t guess.** Graeson makes the game-design decisions: how the game plays, looks and feels, scope and priorities, and big one-way choices like the model. The lead makes every other decision (contracts, schemas, save format, dependencies, tools, process) and directs the builder, who asks the lead. The lead brings Graeson only design questions: in a live session directly, otherwise as a `question` issue.
2. **Don’t make things up.** If you don’t know something, check the docs or test it, and if you still can’t confirm it, say so. Never invent numbers, results or APIs, and never weaken a test to get CI green.
3. Read the design doc and your issue before writing code. If they conflict, ask on the issue instead of guessing.
4. One issue, one branch, one PR. Don’t fix unrelated things on the way, file them as new issues.
5. Every PR adds or updates tests. A feature without a test isn’t done.
6. Only the lead changes `docs/contracts/` and `schemas/`, matching Graeson’s design. Builders who need a change ask the lead on their issue.
7. New content is data files, not code, whenever the engine already supports it.
8. The LLM never gets direct control. Anything it returns goes through the action menu and gets validated.
9. Never edit the live world’s save data by hand. Only lead works on the live VM, under decision 0037.
10. Update the docs in the same PR when behavior changes, and record every answered question in `docs/decisions/`.
11. Leave a short handoff note on the issue when you stop, so the other account can pick it up.

### Villager requests become GitHub issues

This is the loop that makes the world grow on its own. When you hit **build it** on a request the game can’t grant yet, the panel opens a GitHub issue for you.

1. A villager posts a request, like “Mira thinks wind could turn the grindstone.”
2. You tap **build it** on the phone panel.
3. The panel opens an issue labeled `villager-request` with who asked, why, the village and the era.
4. The lead turns it into a spec: which data files, any new actions, any new art.
5. A builder makes it, CI checks it, and it merges and rides the nightly update to live.
6. The content hot-loads, and the villagers who asked get told their god came through.

### Week one checklist

Claude only, while Gemini’s approval is pending. The goal by the end of the week: phase 1 issues open and the first PR merged by an agent.

- [ ] Pick a project name and create the private repo
- [ ] Create the `godworld-dev` VM, install Godot 4, Python, git, Node and Claude Code
- [ ] Sign both Claude accounts in to Claude Code on the dev VM, each as its own Linux user
- [ ] Lead session: write CLAUDE.md, the repo skeleton and `docs/design.md` from this doc
- [ ] Lead session: set up GitHub Actions CI with the content check and an empty sim test
- [ ] Turn on branch protection and auto-merge for main
- [ ] Lead session: break phase 1 (foundations) into issues with acceptance criteria
- [ ] Builder session: take the first issue through to an auto-merged PR
- [ ] Install llama.cpp on the dev VM and benchmark a 4B model for thoughts per minute
- [ ] Create the `godworld-live` VM (it stays empty until phase 1 runs on staging)
