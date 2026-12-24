# god-world

A persistent 3D god game. Little AI villagers live in a Godot world that runs 24/7 on a home server. A local LLM decides what they think and do, and you are their god.

- **Design:** [`docs/design.md`](docs/design.md) is the full design. Read it first.
- **Agent rules:** [`CLAUDE.md`](CLAUDE.md) holds the rules every agent follows (rule zero: ask, don't guess).
- **Decisions:** [`docs/decisions/`](docs/decisions/) has one short note per answered design question.

## Layout

| Folder | What's in it |
| --- | --- |
| `docs/` | Design doc, `contracts/` (sim-to-brain API, lead only), `decisions/` |
| `sim/` | Godot 4.7 project, GDScript. Builds both the headless server and the PC client |
| `brain/` | Python service: thought queue, memory, prompts, LLM calls |
| `panel/` | Phone and web panel (phase 6) |
| `content/` | JSON data files, one folder per type (`content/actions/bake_bread.json`) |
| `schemas/` | JSON Schemas (draft 2020-12) that every content file must pass |
| `tests/` | Sim soak tests, brain tests, content checks |
| `infra/` | VM setup, systemd units, deploy and backup scripts |

## Setup (dev VM)

You need:

- [uv](https://docs.astral.sh/uv/) in `~/.local/bin/uv`
- Godot 4.7.2 stable (Linux x86_64) in `~/.local/bin/godot`, the same version CI uses

```sh
make setup   # creates .venv with the Python tools via uv, installs git hooks
make lint    # every formatter and linter, same as CI
make test    # runs every test suite: content check, brain tests, sim tests
```

Run `make help` to list every target.

## Running the sim

```sh
infra/run-server.sh                              # run the world; Ctrl+C or SIGTERM saves and stops
godot --headless --path sim -- --run-ticks 1440  # run one game day as fast as possible, then exit
godot --headless --path sim -- --smoke-test      # check that the project boots, then exit
```

One tick is one game minute. Speed only changes how often ticks run (`seconds_per_tick` in `content/config/world.json`, decision 0016):

| Speed | When | Real seconds per tick |
| --- | --- | --- |
| Idle | no client is connected, and always right after a start | 15 |
| Normal | a client is connected | 5 |
| Fast | a client asked for it: until it says stop, or until morning, the next season or N days. It ends when the last client leaves | 0.8 |

With no client connected, the world also runs at the light detail level: walking villagers aren't moved step by step, but they arrive on the same tick as they would have.

The world's start time and the season names are placeholders to tune in `content/config/world.json`.

### PC client

Started without `--server`, the project is the PC client. It shows a server's world and never runs its own, so closing it changes nothing.

- **Run it:** `godot --path sim`, or build the Windows version with `make export-windows` and copy all three files in `sim/build/windows/`.
- **Pick the server:** it connects to `godworld-dev:8770` (the staging world) until you type another address, which it remembers. `-- --connect HOST:PORT` picks one for a single run.
- **In the wreck** everybody has a blanket of their own and can be seen on it at night, children next to a parent (#594, `sim/client/blankets.gd`).
- **After a shipwreck** it opens at the wreck until the first house stands, and nothing stands around the campfire or the homes until the second one (`sim/client/shipwreck.gd`). Once they take the ship apart, its beach stays for good as a place called "The landing" (`sim/shelter.gd`).
- **Where it opens:** close to the well, on the side from where one sees the most houses, or where it was left the last time in that world (`sim/client/viewpoint.gd`, and the numbers in `arrival.gd`).
- **Controls:** WASD to fly, slowly among people and faster high up, Q and E for down and up, Shift for faster, right-drag to look around. The wheel zooms toward the mouse, out to where the whole island just fits. Home goes back to the village. Click a villager to inspect them, and anywhere else to close the inspector. A double click glides to them and goes along, until a movement key is pressed. "Village" lists everybody who lives here with what they're doing: a click goes to them, and a double click goes along.
- **Models:** a place is drawn with the model of its content id from `sim/models/`, and as a plain box when there's none. Buildings go up stage by stage, and fields, gathering places, stores, chimneys and windows show how things are right now. `sim/client/model_library.gd` finds the model, and `sim/client/placed_model.gd` shows its parts. How strong each effect is stands in `sim/client/look/effects.json`: 0.5 is half of it.
- **Light:** the season, the hour and the weather come from the world (`sim/client/daylight.gd`), and the look is the look test's. Grass, flowers and single trees grow by the world's id where nobody builds or walks (`sim/client/plants.gd`), with thick grass around the camera that the graphics card places by itself (`sim/client/carpet.gd`), paths show where people walk, and what stands around a house tells who lives there (`sim/client/yard.gd`). For a big village in every light, with frame times: `godot --path sim -s "$PWD/tests/sim/village_show.gd" -- --times`.
- **The land** can change while one looks. Its heights (`sim/client/hills.gd`) are one picture that the ground, the plants, the sea and the prints read in their shaders, so a hill grows softly over the game minute and nothing is made anew. A forest from the god shoots up.
- **Always moving:** there's one wind for grass, trees, smoke and water, and it goes over the island in waves (`sim/client/look/shaders/wind.gdshaderinc`). The sea with its foam, birds, butterflies, fireflies and footprints are the artist's, and `sim/client/alive.gd` says where they go and when: never more than two kinds of small life at once, and none in the rain or in fast speed. Rain leaves puddles, and a drought yellow grass (`sim/client/daylight.gd`). All of it is only in the app, and each has its strength in `effects.json`.
- **The window** fills the screen without a border. F11 switches to a window and back, and it opens the way it was left, on the same screen (`sim/client/screen.gd`). The higher it is, the larger everything in it. `--resolution 1280x720` or `--windowed` wins over that.
- **The windows in it** wear one theme (`sim/client/cozy.gd`) made of the artist's frames, with the fonts IM Fell English and Nunito (both OFL, licences in `sim/client/fonts/`). Lists open from small buttons, so the world gets the room. The buttons at the bottom left are the keys and the graphics (?), bigger text (Aa) and the chronicle. To look at all of them without a server: `godot --path sim -s "$PWD/tests/sim/windows_show.gd"`.
- **Weaker graphics cards:** the button, or `-- --graphics=light`, has coarser shadows, half the plants, calmer water and less small life, and `--graphics=full` goes back. It's remembered.
- **People** are put together from the artist's kit (`sim/client/person.gd`), and `sim/client/crowd.gd` says where they are, what they turn to and who they're with. The sim's people cross the island faster than legs can, so `sim/client/look/walking.json` has three ways to deal with that, and `-- --walking=B` picks one for a single run. To look at everything they do: `godot --path sim -s "$PWD/tests/sim/people_show.gd"`.
- **Names** are small and all one size. Only one shows at a time: that of the villager closest to the mouse, of the building or grave right under it, or else of whoever is selected.
- **Families:** the inspector shows someone's partner, parents and children. Click a name to open their card. The dead have a card too: click their name, or their grave. Pointing at a grave shows who lies there.
- **The god's powers** (P, or the button at the bottom right): pick a card, then point. A ring shows where a gift lands or who and what is meant. Escape or a short right click puts it away. Somebody ill in bed can be picked by name. The answer shows where you pointed, in the sim's words. Blessings, healing, dreams, omens and the weather he makes have looks of their own (`sim/client/god_looks.gd`), which are left out in fast speed. The cards come from `world_static`, so a new file in `content/powers/` needs no code here. An icon `sim/client/look/ui/powers/<id>.svg` is used once it's there. To try it on a small world of its own: `godot --path sim -s "$PWD/tests/sim/powers_show.gd"`. They can also be typed like an order, "drop 40 wood by the well", alone or together with orders (`sim/typed_powers.gd`): nothing happens before the read-back is confirmed.
- **Cloaks** (#533): on cold days whoever has a cloak that was handed down to them wears it, with a patch in the colour of each family that had it before. A family keeps its colour for good, also when others die out (`number_of` in `sim/client/looks.gd`).
- **Low tide** (#665, `sim/client/look/low_tide.gd`): a few times a season the sea goes out within a minute and leaves wet sand, pools, shells and weed. Whoever works at the shell beach combs the sand then, and never stands in the water.
- **Water inland** (#541, `sim/client/inland.gd`): a carved stream gets a bed of its own and runs down to the sea, and people wade through it, with rings around their legs. A new one comes down from its spring once the bed is dug. A flood rises and falls over some hours. Nothing grows in a stream, and nobody leaves prints in water.
- **Talk** on a villager's card opens a talk with them right there (#332, `sim/client/chat_box.gd`). Their answer appears while it's still being written. When a line of yours was a request, the card shows what they'd do, with "Go ahead" and "Cancel". If they didn't notice, press "Make this an order" under it. "Say goodbye" or closing the card ends the talk. Clicking elsewhere doesn't, and it's there again on their card.
- **How loud it is** (#529): under "?" there's a slider for all of it, one for nature and one for the village, and whether it's quiet while another window is in front (`sim/client/volume.gd`). All of it is remembered.
- **Weddings and funerals** (#470, `sim/client/feast.gd`): an hour before a wedding an arch, benches and garlands come out by the well, where there's room. The couple stands under the arch and the guests sit down, or stand when the seats are taken. A narrow square gets a small wedding without benches. At a funeral there are flowers and candles around the grave.
- **Days after** (#470, `sim/client/days_after.gd`): flags in the colours of both families hang over the square for three days after a wedding. A garland stays round the couple's door and gets fuller every year. When one of them dies it stays as it is, as long as the other one lives there. Flowers lie on a new grave for four days.
- **Lantern boats** (#470, `sim/client/big_days.gd`): on the evening after a funeral, everybody who was there kneels at the shore and sets a boat with a lantern on the water. They drift out and go dark one by one, over about two hours of the game.
- **Full or empty** (#713, `sim/client/stocks.gd`): a storehouse has stacks of wood, stone and food beside it that grow and shrink with what's in it, a drying rack is bare without food, and a bakery shows its bread.
- **The evening by the campfire** (#646, `sim/client/fireside.gd`): from 19:00 on whoever is there sits on the logs, all around the fire, with families and friends beside each other. The others stand in the gaps.
- **How people stand with each other** (#532, `sim/client/company.gd`): friends and couples step closer, rivals keep a step apart, and whoever comforts somebody who mourns stands beside them. Whoever trusts you a lot looks up and smiles when you do something near, and whoever fears you ducks. Only close by, and not in fast speed. In the evening the oldest pair at the well sits down on the bench there (`sim/client/bench.gd`).
- **The well remembers** (#533, `sim/client/old_well.gd`): its rim wears down with the years, and a small sign in its stones stands for every birth and wedding. With the mouse on one you read who that was. After a shipwreck it's the first well they dig.
- **Pictures** (F12, #533, `sim/client/photo_mode.gd`): all windows and names go, and the camera stays free. Enter or a click takes the picture. It gets a sheet of parchment with a line you type and the village's date, and is saved as a PNG in the folder `god-world` in your Pictures.
- **A farewell** (#533, `sim/client/last_evening.gd`): somebody old who won't recover sits down by the well or their door in the evening and falls asleep. A light goes up to their stars, and whoever is near looks up. Their hat or cane stays there until the funeral.
- **The stars remember** (#533, `sim/client/stars.gd`): everybody who died has a few stars in the shape of what they did, next to those of the person they were married to. Point at them on a clear night to read who it was. On the day of the year that they died they're the brightest.
- **Animals** (#630, `sim/client/creatures.gd`): sheep and hens are in their pens, as many as there are, up to 12 of each. They graze, sleep at night and go under the roof in a storm. When the fence breaks, those who get out run to the field, and later somebody takes them home: a sheep on a rope, and the hens in front. Dogs keep beside the person they belong to, and with the mouse on one you read its name. The geese are where they've gone to steal something, and hiss at whoever comes too close. Cats lie on a crate or by the wall of their store, go round it at night, and are inside in the rain.
- **A small sign** (`sim/client/news_sign.gd`) at the top tells when something is begun or finished, somebody is born, marries or comes to stay, or asks for something. It's gone after some seconds, and a click flies there. In fast speed there's none.
- **The chronicle** (C) has the daily news and the village's history, newest first, with the people in it to click on.
- **While you were away:** when you come back after more than 6 game hours, a box says what you missed, until you close it. This needs the brain running. The client keeps the last tick it saw of each server in its own settings.
- **Speed:** the buttons under the date fast-forward until you stop, until morning, until the next season or for 1 to 40 days. "Normal" cancels it.
- **The village:** the wooden board at the top left counts what's in store. "Village" opens the lists: what each store holds, how far each building site is, and what's left at the spots that can run out. What villagers ask for waits behind the "requests" button, as notes with a picture of who asks.
- **Commands:** press Enter, type what the villagers should do and press Enter again (Escape closes the box). It goes to the selected villager, or to everyone if nobody is selected. The village answers with its plan, and nothing happens until you press Confirm. Every open client shows the same plan, and the first answer counts. This needs the brain running.
- **When the server is down** it keeps trying every 5 seconds.
- **Check it without a window:** `godot --headless --path sim -- --self-test HOST:PORT` connects, inspects a villager and compares the island, with models and with boxes, and the village panel with what the server sent. It exits with 0, or with 1 and the reason. It works in the exported build too.

The art is made in `art/look_test/`, and the game has copies of what it needs. After a model, a shader or the palette has changed there, run `uv run python art/to_game.py` and then `godot --headless --path sim --import`, and commit all of it: `make test-art` fails while the two differ. To look at every model with everything changing, on a real screen: `godot --path sim -s "$PWD/tests/sim/model_show.gd"`.

The server listens for clients on `client_port` in `content/config/world.json`, or on the port given by `--client-port N` (0 picks any free one, which it prints). The messages are in [`docs/contracts/sim-client.md`](docs/contracts/sim-client.md). There's no login, so keep the port on the Tailscale network. A server that can't get its port refuses to start.

### Phone panel

`infra/panel-server.py` serves a small web page for phones and browsers that shows the same world as the PC client. See [`panel/README.md`](panel/README.md).

### The brain

The server dials the brain service (`brain/README.md`) at `ws://localhost:8765/v1/sim`, or at the address given by `--brain-url URL`. While there's no brain it tries again every 5 seconds, and the world runs exactly the same. `--brain-url none` turns this off. The messages are in [`docs/contracts/sim-brain.md`](docs/contracts/sim-brain.md), and the server checks each one against `schemas/messages/`. It also passes a client's commands on to the brain, and the brain's plan back to every client. Each morning it asks the brain for every villager's plan: up to three goals for their free time (`content/goals/`, decision 0022). Without one they wander. When two villagers talk, it asks how that went, which makes them like each other a little more or less; lonely villagers look for the one they like most first. At bedtime it asks each villager to look back on their day, which the brain keeps. While a client inspects a villager, it asks the brain what's on their mind. It also tells the brain what villagers will remember: talks, orders they obeyed, goals they reached and needs that got urgent. Once a plan is confirmed, villagers carry out its orders (`content/orders/`, decision 0020). One that costs a villager a lot, such as leaving a meal, they think about first: they may do it, do it grudgingly and slower, or refuse, and each answer moves their trust in you (decision 0024; the numbers are `pushback` in `content/config/world.json`). Without a brain or an answer they just do it. The command box then says who refused and who went grudgingly. They stop on arrival or at the order's end time, and waiting ends early at bedtime or when a need drops below `urgent_need_below`.

### Changing over time

One evening a week, a villager who looks back on the day also says how the week changed them (`sim/drift.gd`, decision 0026). They see how they felt about each of its days, and can become a little more or less of one or two traits, with a reason that they remember. It's part of the reflection they make anyway, so it costs no thought, and it's a different evening for different villagers. `drift` in `content/config/world.json` says how often, and how far a trait can move at once.

### The request board

What villagers want from you waits on the board (`sim/requests.gd`, decision 0036): buildings that they ask for in their morning plan, and ideas for things the game doesn't have. The ideas come from the scholar, the most curious adult, who thinks by the well instead of gathering and gets `thinking.scholar_extra_thoughts` extra thoughts a day (decision 0034). About every second one, and all of them while the board is full, is about learning instead: the scholar picks one of the techs that the village could learn next, and that brings it closer (#439). There's one for every `thinking.villagers_per_scholar` villagers. Others can back a request. You can say yes to a building, no to anything, or "build it" to an idea, which then stays up as being made until its content is in the game (`content/fulfilments/`). Everyone who asked or backed it remembers your answer. Unanswered buildings close after `proposals.expire_days`, and at most `proposals.max_open` requests can wait at once (`content/config/world.json`). Clients get the board in every snapshot. Both the PC client and the phone panel show it. "Build it" also opens a filled-in GitHub issue for you to submit.

How much someone thinks depends on who they are (`sim/curiosity.gd`, decision 0034). The curious and the driven are asked about more of their talks, and get more ideas a day as a scholar, than the lazy and the set in their ways, between `thinking.trait_scale.min` and `max` times the usual. A talk nobody is asked about is small talk: it still happens and is remembered, but not what was said. Morning plans and evening reflections stay the same for everybody.

### Ages and families

Everyone gets `ageing.years_per_season` older as a season begins (`content/config/world.json`, decision 0039), and remembers a birthday (`sim/ageing.gd`). Changing that number only changes how fast they age from then on. Villagers keep who their parents are, and a pair is `courting`, `engaged` or `married` (`sim/relationships.gd`). What someone can do depends on their age (`ageing` and `life_stages` in the config):

- **Small children** stay at home and think nothing. Food comes to them from the nearest store.
- **Children from 6** plan every other day and otherwise go where a parent goes. They obey you without a thought. From 12 they help with a parent's work at half speed, but never with building.
- **Adults from 16** get a job at the next hand-out.
- **Elders from 60** stop working and walk slower. From 70, each birthday has a growing chance that they fall ill. They stay in bed for a day, and their family asks you for help on the board. If you have someone look after them ("look after Hanne"), they get better about half the time (`recover_chance`). Otherwise they die.

Hunger kills too (`sim/deaths.gd`, the numbers are `death` in the config). After 3 days at 0 a villager is sick, stays in bed and has a request on the board. Any food in a store is brought to them, and eating ends it. With empty stores they still get up to look for food, at half speed. Otherwise they die a day later. The dead leave the map and are kept in the save. Everyone comes to the well for the funeral the next morning, and the grave stays near it, where nothing gets built. Family and close friends mourn for 3 days, which their thoughts know about. A child with no parents left moves in with a relative, or where there's most room. If everyone dies, the world goes on empty.

Couples form step by step (`sim/courting.gd`, the numbers are `courting` in the config). In a morning plan, someone can ask a close friend to court. The other one answers in one of their next two plans. While they court, they spend their free time together, sit together at meals and talk sooner. After 3 days one can propose, and 2 days later, when work ends, everyone comes to the well for the wedding. It ends early if one of them wants out, if they stop getting along, or if you forbid it ("Jory shouldn't court Mira"). You can't make anyone court. After the wedding they move in together, with the children who still live with them, or ask you for a house if none has room. Nobody under 18 courts, and neither do relatives as close as cousins or villagers more than 15 years apart.

A married couple can have a child (`sim/births.gd`, the numbers are `births` in the config) if there's a free bed at home, both are well and under 50, and the stores hold 3 days of food for everyone. It's born 3 days after the village first hears of it, and its parents choose the name in a morning plan. The names come from `content/names/first.json`. There are never more than 30 villagers.

For now nothing changes families: the first families come from `content/villagers/`, and a world saved before that gets them when it loads. The brain and the inspector's details get everyone's family as `kin` (`sim/families.gd`).

### Fields

A field is a building (`content/buildings/field.json`) that grows food through the year (`sim/farming.gd`, the numbers are `farming` in the config). Farmers plant it in spring, tend it for an hour a day in summer and bring in the harvest in autumn. What isn't harvested by winter is lost, and a crop that nobody tends gives half. `harvest` is what one well-tended field gives in a year. The morning hand-out makes one farmer for every 3 fields while the stores hold food for less than about a year (2.25 times `food_days`), or when a crop is already in the ground. A field that isn't planted in spring feeds nobody until autumn of the next year, so a full store in spring is no reason to skip it. The village puts up fields for the same reason, up to one for every 2 people.

### Building on their own

Every morning at 6 the sim looks at what the village lacks (`sim/village_needs.gd`: food, homes, keeping food, stores near the work, tools) and the villagers start one building that helps (`sim/self_build.gd`, decision 0043, `self_build` in the config). They only do that if they know how to build it, it costs no more than `max_cost` in all, the materials are in the stores or on the island, and fewer than `max_projects` of their own are going up. It costs no thought. What's too much for them they ask for on the board. You can stop a building ("stop building the storehouse", and what was brought there goes back), or have them stop starting any ("don't build on your own"), until you allow it again.

### Trades

Every adult keeps a trade (`sim/trades.gd`, the numbers are `trades` in the config): a job from `content/jobs/`, picked once from their traits, what the village is short of, what others do already and what their parents do. The first villagers and those in older saves get theirs on the next morning, children when they turn 16. The morning hand-out (`sim/jobs.gd`) sends them to it. When it has no work today they do something else that's needed, and when a building, the fields or the food stores badly need hands, up to half of them help out for the day. A job you give someone still wins.

A day with 2 hours at their trade counts as practice, and after `days_to_master` days they're `max_speed` times as fast at it. Fishers have spots of their own (`job` in a place's `resource`). A healer goes to whoever is ill by themselves, day or night, and adds `healer_bonus` to the chance that they get better.

### Techs

What the village can make depends on what it has learned (`sim/techs.gd`, `content/techs/`, decision 0045). Villagers learn a tech by doing the work it belongs to, and scholars add points with every thought. A tech opens buildings and recipes, or makes work better, and its line goes in the news and the history.

### Everyday life

These run by rule, without a thought. Each has its numbers under the name in brackets in `content/config/world.json`, and most have an `on` there that turns them off.

- **Talks** (`talks`): how well two people fit, how they feel about each other, what kind of day they have, and some luck decide whether a talk goes well. The model writes it to match. So friends, couples and rivals come about by themselves, and who only sees each other often gets used to each other.
- **Tiredness** (`tiredness`): long days, bad nights and hunger add up, and make people slower. A usual week doesn't.
- **Accidents** (`accidents`): now and then someone gets hurt at work and stays in bed for a few days. A healer halves that. Nobody dies of it.
- **Sickness** (`sickness`, `diet`): it spreads in a house and through talks, and passes. Eating mostly one thing makes it likelier. It only kills the starving, and those in their last illness.
- **Overused places** (`overuse`): a place that's picked nearly bare grows back slowly. Gatherers spare such places while there's food.
- **Seed** (`seed`): after a very poor harvest there's less to plant, for two years at most.
- **Rats** (`rats`): stores that stay full draw them. A drying rack nearby helps, and someone clears them out when it gets bad.
- **Evenings** (`evenings`): from 19:00 people drift to the well.
- **Habits** (`habits`): what someone does at the same hour on 8 of 10 days, they keep doing. At most two each.
- **Reputation** (`reputation`): families get known for being generous, grasping, hard-working, idle, peaceful or quarrelsome.
- **Feuds** (`feuds`): quarrels and broken engagements leave grudges, and enough of them make two families feud. It fades, or ends with a kindness or a wedding.
- **Guilds** (`guilds`): four adults with one trade form a guild with a master. They teach each other, and shift a little who takes up the trade.
- **Lamps and hearths** (`light`, `hearth`): a house with lamp oil sits up until 22:30, and the others go to bed at 21:30.

To see how a village does over years without a model: `godot --headless --path sim -s $PWD/tests/sim/year.gd -- <years>` (more options in the file). Several worlds at once run on GitHub instead: `gh workflow run village-runs.yml -f branch=<branch> -f years=2 -f people="15 30" -f seeds="ada bea"`. Each world gets a table in the run's summary, and its log is kept for 14 days.

### While you were away

The world keeps a chronicle (`sim/chronicle.gd`): one line for each talk with a known subject, finished building, and request that you answered or that got made, up to the newest 200. When a client says in its `hello` that it last saw a tick more than 6 game hours back, the sim asks the brain for a recap of what's in there since then (`sim/recaps.gd`), and sends the few sentences to that client only. Only one is written at a time. Without a brain there's no recap. The panel will show it with #254.

### History and news

Next to its recent lines, the chronicle keeps a history for good (decision 0040): every birth, wedding and death, the first building of each kind, and what you built through "build it". At midnight the brain writes the news of the day that ended, a sentence or two from that day's lines, queued like an evening reflection (`sim/news.gd`). A day on which nothing happened costs no thought and has no news. The news also goes in the recent lines, so a recap can use it. Clients get the whole history and the last 7 days of news when they connect, and then each new entry.

### Saves

The server saves every game hour (`autosave_every_ticks` in `content/config/world.json`) and when it stops, and picks up the save when it starts again. Saves are SQLite files named `<world_id>.sqlite` in Godot's `user://saves/`, or in the folder given by `--save-dir PATH`. `--run-ticks` only loads and saves when it's given `--save-dir`.

With nobody connected, the world runs slowly (idle). `--never-idle` keeps it at normal speed, watched or not. That's for the live world.

Start the server with `infra/run-server.sh`, not `godot ... -- --server`: Godot dies on SIGTERM without running any script, so on its own it loses everything since the last autosave. A save folder holds one world. If a save can't be read, or there's more than one, the sim refuses to start instead of beginning a new world. A place that's new in `content/places/` is added when the world loads, and villagers in its way step aside. Places that are already in the world never change or disappear, whatever `content/` says. If a new place can't be reached, or cuts off part of another one, the sim refuses to start.

## Workflow

Issues go to PRs, one issue per branch and one PR per issue. PRs auto-merge when the `ci` check is green and there's no `hold` label. See `CLAUDE.md` for the full workflow.
