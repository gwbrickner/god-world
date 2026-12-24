# Look test

One small scene that shows what god-world looks like (#323), by
[the art bible](../../docs/art-bible.md). It's a Godot project of its own, and
nothing in `sim/` uses it.

**What it shows:** a thatched house, trees, two villagers, a yard and a garden, in four
seasons, three kinds of weather and three times of day. It's always the same set of
models. `--village` adds 29 more homes round a well, and `--small-village` shows a small
village instead: three houses, a store, a workshop and a field round their well, and fifteen
people who are all busy with something.

## Everyone at work

Double-click `moves.cmd` to see everything villagers do, at once, and some of them walking
round the others, with the animals in front. A goes closer to the animals, G shows the gestures, and
Esc ends it. `shots/sheet_moves.jpg`, `shots/sheet_more_moves.jpg`,
`shots/sheet_walks.jpg`, `shots/sheet_gestures.jpg` and `shots/sheet_animal_moves.jpg`
have a few moments of each.

## The slide show

Double-click `slideshow.cmd` on a Windows PC with Godot 4.7. Ten views, six seconds each, with a
slow camera, over and over. The arrow keys go on and back, and Esc ends it. Which views, in what
order and where the camera goes is in `slideshow.json`.

## Run it

```bash
godot --path art/look_test                              # look around
godot --path art/look_test -- --shots                   # saves shots/*.jpg and prints frame times
godot --path art/look_test -- --village --shots         # the picture of the village
godot --path art/look_test -- --village --times=village # frame times in six kinds of weather
```

The first day of the world, on the beach where the first families landed, is a scene of its own:

```bash
godot --path art/look_test res://first_day.tscn -- --shots       # shots/first_day.jpg and first_day_people.jpg
godot --path art/look_test res://slideshow.tscn -- --page        # shots/slideshow.jpg, every slide on one page
godot --path art/look_test res://moves.tscn -- --shots           # shots/moves.jpg, everyone at once
```

Contact sheets show the models side by side with their names, and a villager for scale:

```bash
godot --path art/look_test -- --small-village --shots              # shots/small_village.jpg and small_village_people.jpg
godot --path art/look_test -- --small-village --evening --look=winter,clear,dusk --shots   # everyone round the well
godot --path art/look_test res://sheet.tscn -- --sheet=buildings   # shots/sheet_buildings.jpg
godot --path art/look_test -s icon_sheet.gd                        # shots/sheet_icons.jpg
godot --path art/look_test res://windows.tscn -- --shots           # shots/windows.jpg and sheet_portraits.jpg
godot --path art/look_test res://photo_show.tscn                   # shots/sheet_photos.jpg
```

The sheets are `buildings`, `houses`, `land`, `places`, `worn_well`, `cloak`, `town`, `finery`, `gather`, `dig`, `memory`, `people`,
`people_any`, `people_at_work`, `moves`, `more_moves`, `walks`, `gestures`, `pairs`, `animals`,
`animal_moves`, `ages`, `rebuild`, `stores`, `scaffold`, `fire`, `weather`, `weather_trades`, `big_days`, `gifts`,
`blessings`, `shore`, `ground`, `leaves` and `items`.

Keys: 1 to 7 change the view, S the season, W the weather, T the time of day, and Space
steps through all of them. More arguments: `--look=winter,storm,night`,
`--house=house_03` and `--clay` (shapes only).

The pictures and times need a graphics card, so they don't work with `--headless`.

Tests: `tests/art/smoke.sh` loads the scene headless. `pytest tests/art` checks
`palette.json` against the art bible, and that every model fits the game: its name, size,
parts, spots, levels of detail, paints and number of triangles.

## Frame times

On Graeson's PC (RTX 4060 Ti), 1920 by 1080, 4x MSAA, shadows on, 400 frames each. In
view: 30 homes made from the 8 different houses, 31 people and 258 trees. The goal is
under 8 ms.

| Season, weather, time | ms a frame |
| --- | --- |
| summer, clear, noon | 5.19 |
| summer, storm, noon | 5.34 |
| summer, clear, night | 5.37 |
| autumn, storm, night | 5.27 |
| winter, clear, noon | 4.85 |
| winter, storm, night | 4.96 |

With 30 different houses, an earlier version of this village took the same time.

## What's here

| File | What it is |
| --- | --- |
| `palette.json` | Every colour, the art bible's. `order` is each paint's column in the palette texture: only ever add to its end |
| `look_test.gd` | The scene: ground, house, yard, trees, village, views |
| `small_village.gd` | What stands in the small village, and who lives there |
| `model_set.gd` | Puts a model in the scene: paint, levels of detail, wind |
| `wedding_flags.gd` | Flags over the square after a wedding, and the garland at a couple's door |
| `remembered.gd`, `shaders/remembered.gdshader` | The stars of those who died |
| `farewell.gd`, `shaders/fading.gdshader` | How somebody old goes: the light, and what they leave |
| `farewell_show.gd` | Every moment of it on one page |
| `worn_well.gd` | What the years do to the well: a worn rim, and a sign for each birth and wedding |
| `big_days.gd`, `big_days.json` | Puts up a wedding, a festival or a funeral, on any ground. `big_day_checks.gd` checks it |
| `growing.gd` | How a forest from the god shoots out of the ground |
| `landing.gd`, `gifts.json` | How a gift from the god comes down, and the picture of it by the well |
| `blessing.gd` | The light of a blessing, on a person, a field or a building |
| `ui/draw.py`, `ui/` | Draws the parts of the app's windows and all icons, in the palette's colours |
| `frames.gd` | Gives the app a window, a button, an icon or a portrait in its ring |
| `portrait.gd` | Takes a small round picture of any villager |
| `windows.gd`, `icon_sheet.gd` | A mock-up of the app's windows, and all the icons |
| `photo_frame.gd`, `photo_show.gd` | The parchment round a photo of the village, and four examples |
| `people.gd`, `people.json` | Puts together a villager: size, trade, clothes, hair, colours and pose |
| `animals.gd`, `animals.json` | Puts an animal in the scene: its coat, what it's doing, hen or rooster. Leans it with a slope |
| `sheet.gd`, `sheet_*.json` | The contact sheets |
| `first_day.gd`, `first_day.json` | The first day: the beach, the sea, the wreck, the first families and their footprints |
| `moves.gd`, `moves.json` | What villagers do, as movements that repeat |
| `gestures.gd`, `gestures.json` | Gestures: short, once, on top of any movement |
| `gesture_layer.gd` | Lays a gesture over the movement, and takes it away again |
| `gesture_checks.gd`, `gesture_show.gd` | The check of the gestures, and all of them at once |
| `animal_moves.gd`, `animal_moves.json` | What animals do: a list for all with two legs, one for all with four, and what's special about each kind |
| `fire.gd`, `shaders/flame.gdshader` | The flames, coals, smoke and light of the open fire |
| `lead.gd` | The rope between somebody and the animal they lead |
| `poser.gd` | Bends the bones, for poses and for movements |
| `feet.gd` | Keeps feet on the ground, between two movements and on a slope |
| `paws.gd` | The same for animals, between two movements |
| `animal_checks.gd` | The check that animals' feet stay on the ground |
| `checks/` | Finds hands and tools that go through a body or clothes, for whoever makes a movement |
| `moves_show.gd` | All the movements at once, and the check that they fit every size of body |
| `slideshow.gd`, `slideshow.json` | The slide show |
| `ground_map.gd` | Worn trails and the shade beside walls, in one small texture for the ground |
| `mood.gd` | Season, weather and time of day: numbers and colours that blend |
| `woods.gd` | Every kind of tree at every age: which model, and at what size |
| `felling.gd`, `shaders/wood_face.gdshader` | A tree that falls, and goes home piece by piece |
| `bolt.gd`, `shaders/bolt.gdshader`, `strike_*.gdshader`, `spark.gdshader` | His own lightning: a bolt that hits, right there |
| `lightning.gd` | Soft flashes over the hills in a storm, and when thunder has to follow |
| `paints.gd` | The two materials everything shares, and the palette texture they read |
| `scaffolding.gd` | Puts scaffolding along the sides of a building |
| `small_life.gd` | Butterflies, bees, fireflies and jumping fish, and which small life is out at what season, hour and weather |
| `flock.gd` | Small birds that hop, peck, and fly to another place when somebody comes near |
| `water.gd`, `shaders/water.gdshader` | The sea of the game: waves, foam, glitter, and rings around posts |
| `streams.gd` | Makes smooth streams of the cells the sim sends, and digs their beds |
| `stream_water.gd`, `shaders/stream.gdshader` | The water in them, with a spring, stones and reeds |
| `lantern_boats.gd`, `shaders/afloat.gdshader` | The paper boats with lanterns, on the evening after a funeral |
| `flood_water.gd`, `shaders/flood.gdshader` | Still brown water over low land, that rises and falls |
| `inland_show.gd` | Two streams and a flood on a small island, and their check |
| `footprints.gd` | Prints in snow, mud and sand that fill up again |
| `shaders/traces.gdshaderinc` | Puddles, for the shader of any ground |
| `life_show.gd` | All of these in one scene, and their check |
| `weather_fall.gd` | Rain, snow, petals and falling leaves |
| `scatter.gd` | Where the grass, flowers, bushes and stones go |
| `shapes.gd` | The ground's shape |
| `models/` | The models: a `.py` script makes each `.glb`, from the parts in `kit.py`. `shell.py` has walls, roofs, doors and windows for every building. `house.py`, `works.py` (store, workshop, bakery, rack), `land.py` (field, pen, building site, scaffolding) and `places.py` (well, waterhole, campfire, graves, monument) use them. `age.py` makes what the years do to a house, and `stocks.py` what a store has piled up around it. `nature.py` makes the places where people gather, `shore.py` the wreck in three stages, the boat and crates, `animals.py` the animals, and `items.py` small things. `life.py` makes the butterfly, the sparrow, the bee and the fish that jumps, which are drawn many at once too. `cover.py` and `meadow.py` make what grows and lies on the ground, and `brook.py` what stands beside a stream, each one small mesh that the game draws many times. `people.py` makes the villagers |
| `models/models.json` | What each model is, for the check |
| `shaders/` | The painted feel (`paint.gdshaderinc`), shared by the models and the ground, the sky, and the beach and the sea |
| `shots/` | The latest pictures |

## Make a model

A script builds from `kit.Building(name)`: `.part("walls")` starts a part, `.spot("door", ...)`
marks a place, and `.finish(folder, budget=...)` writes the three levels of detail. Add the
model to `models.json`, and the check tells you what doesn't fit. A model with
states, like a field, has all of them in one file, and `models.json` lists them: the game shows
one at a time.

## Show how much is left

Berries, nuts, mushrooms, fish, shells, reeds, clay, stone and ore each have a model with the
parts `full`, `half` and `low`. Show one of them and hide the other two. The rest of the model,
like the bushes themselves, always shows. So when nothing is left, hide all three: then the
bushes have no berries. Places by the water have a part `water` for where the
game has none of its own. Hide it where it does. Its far side is straight, so it meets the sea.
`shore.glb` is a long beach for pictures only.

`field.glb` shows one state at a time on its `turned soil`: `planted`, `growing`, `ripe`, and after
the harvest `stubble`.

## Pull the cart

Whoever pulls `cart.glb` does `pull`, with the middle of the cart 1.14 m behind them and its shafts
(+x) toward them. On level ground the shafts are 3 degrees higher than when it rests, so that its
legs don't drag. The part `wheels` turns round the spot `axle`, by the way it has gone divided by
the wheel's radius of 0.335 m:

```gdscript
# `axle` is the spot's place in the cart, `gone` the metres so far.
var turn := Basis(Vector3.BACK, -gone / 0.335)
wheels.transform = Transform3D(turn, axle - turn * axle)
```

## Build on a big deposit

`quarry_crane` stands on `quarry_1`, `clay_works` on `clay_pit` and `mine` on `ore_outcrop`: at the
same spot with the same turn. The deposit stays there and goes on showing how much is left. Their
stages are `frame`, `wheel`, `jib` for the crane, `mill`, `shed` for the clay works, and `tunnel`,
`timbers`, `track` for the mine. The other parts come when it's done.

`deposit_works.gd` moves them by how far somebody has walked:

```gdscript
var works := DepositWorks.new(building)
works.go(metres)          # each frame, 0 while nobody is there
worker.transform = building.global_transform * works.stand()
worker_plays(works.doing())   # walk in the wheel, grind at the clay mill, grind and pull at the mine
```

- **The crane** lifts a block, swings it round to the pile and goes back for the next one, every 16 m.
- **The mine's cart** goes in empty and comes out full.
- Whoever else digs there stands at `work` and `work_2` of the building, not of the deposit.
- `godot --path art/look_test res://deposits.tscn` shows all three at work.

## A torn roof, and a broken tool

`torn_roof.gd` finds a free spot on the roof of any home, away from the chimney and the dormers, and
puts the hole there. It takes about 30 ms the first time for each house model, and nothing after that.

```gdscript
var torn := TornRoof.put_on(models, house, is_tiled)   # null while it has no roof
TornRoof.show(torn, is_tiled, true)                    # with the cloth over it
```

- `is_tiled` is true for the homes of the renaissance: broken tiles lie around the hole, not straw.
- Leave it open for some hours, or until somebody is home, and then show the cloth until it's mended.
- `broken_tool.glb` is an axe with a snapped handle, 80 cm wide, to lie on the ground.

## Things that grow or lie about by themselves

One of each: `wild_berries` (red, and `_02` blue), `wild_mushrooms` (brown, and `_02` yellow),
`wild_nut_tree`, `wild_herbs` (blue flowers, and `_02` white), `wild_stones` (two heaps), `wild_clay`
and `wild_ore`. By the water `wild_reeds` (and `_02` without cattails), `wild_shells` (cockles in the
sand, and `_02` mussels on a rock) and `wild_fish`. What people take is in the parts `goods_1`,
`goods_2` and so on, four to six of them. With a share of it left, show the first `ceili(share * count)`. `body` is always there.

- **Bushes, the nut tree and herbs stay** when they're picked, and are full again next season. In
  winter, and before anything is ripe, show only `body`.
- **Mushrooms, stones, clay and ore go away** with the last piece. Stones and ore leave bare ground,
  which can stay a day or two.
- **Reeds** leave their stubble when they're cut, so they don't have to be drawn small.
- **Shells and mussels** come back with the tides. `wild_shells` belongs on sand that's dry at least at
  low tide, `_02` at the water's edge.
- **`wild_fish` is a shoal that swims in a ring** by itself, drawn one by one or many at a time. Put its
  origin on the surface of the water, not on the ground, where it's at least 60 cm deep, also at low
  tide, and leave its `follows_land` at 0. The ring is 1.7 m wide. In winter show only `body`.
- Turn each one another way, and make it 0.85 to 1.15 as big.

## The floor of a wood

`forest_floor.gd` knows where trees stand close, four or five of them within 7 m. A tree on its own has
nothing of this. `plants.gd` in the app uses it:

- **The ground** gets old leaves, moss and round spots of sun there, from `materials.mark_wood()`.
- **Between the trunks** lie `mossy_log`, `mossy_stone`, `twigs`, ferns and moss, and in spring
  `windflowers` in groups. How many of each is in `THINGS`.
- **The meadow makes way:** few tufts of grass, and none of its flowers.

When a tree is felled, only what's within a few metres changes, and the meadow comes back.

## Let a tree grow, and fell it

`woods.gd` knows four kinds: `broad`, `oak`, `birch` and `pine`. For an age from 0 to 1 it gives the
model and its size. A tree grows a little all the time and never jumps in height: it goes from a
seedling to a young one, a grown one and a tall or old one.

```gdscript
var now := Woods.look("birch", 0.4)          # ["young_tree_02", 1.05]
var tree := models.place(self, now[0], at, turn, now[1])
```

`felling.gd` fells every one of them but a seedling:

```gdscript
# Away from whoever cuts it, and not onto a house, a trunk or a site: [spot, radius] for each.
var way := Felling.way_for(at, Woods.height("birch", 0.4), people, solid)
var felling := Felling.new(palette, models, tree, now[0], way, height_at)
tree.get_parent().add_child(felling)
felling.show_left(0.6)    # how much of its wood nobody has carried off yet
```

- **It takes about 4 seconds** in real time, at every speed of the game: it creaks, tips over, bounces
  once, and leaves and dust fly up. `landed` says when it hits.
- **It lies there as it fell** while `show_left` is 1. With less, its branches are cut off, and its
  trunk is in four pieces that go one by one. At 0 only the stump is left.
- **One that fell before anybody looked:** `felling.lie()`. `show_left` with less than 1 does it by itself.
- **When the stump is gone too,** free the felling. It gives the tree back as it was, so free or hide
  that one first.
- **`leafy`**, the last argument, is `false` for pines and for bare trees in winter.

`-- --day=felling --shots=felling --moment=2.2` saves a picture of all of it.

## Show a building going up

Show the parts of the stages that are done, with `building_site.glb` round them. Scaffolding fits
every building: `scaffold.glb` is one bay, 2 metres long, and `scaffolding.gd` shows how it goes
along a side. It takes the size of the whole model with its roof, puts as many bays in a row as
fit best, and stretches them a little to fill the side.

From the first minute, before anybody has worked on it, `site_marks.gd` marks out a footprint of any
size: bare earth, pegs with a string around it, and the first posts, which lie there ready.

```gdscript
var marks := SiteMarks.new(models, Vector2(w, d), "the place's id", height_at)
building.add_child(marks)
marks.show_ready(0.4)     # so much of the wood has come and isn't built in yet
marks.show_string(false)  # once the walls stand
```

A stage whose pieces come one after the other has a numbered part for each: the clay jars stand
there as `jars_1` to `jars_5`, all of them while the stage is done. What's in them is `goods_1` to
`goods_6`: grain, and then its lid while the next one fills.

- In `scaffold.glb` the wall is on the back (-z), and the bay stands in front of it.
- `lower` always shows. `upper` comes with the roof.
- Each bay has the posts at its left. The last one in a row also shows `lower end` (and
  `upper end`), the posts at its right.
- One bay for each building shows the `ladder`.
- Leave the front free for the door. Two sides are enough: a long one and the back.

## Make a villager

There are four bodies (`adult`, `elder`, `child`, `small_child`), each with its own bones and
with every garment, haircut, hat, tool and load as a part. `People.place` takes a dictionary
and shows only the parts that person has:

```gdscript
_people.place(self, {"trade": "farmer", "cut": "dress", "hair": "hair_bun", "skin": 1,
    "top": "clothes_cool", "family": "green", "pose": "bend"}, Vector3.ZERO)
```

Skin, hair, clothes and the family's colour are set for each person, so everybody shares the same
meshes and the same material. What a trade wears and how a pose bends the bones is in
`people.json`: a new trade or pose needs no code.

`People.dressed` puts the same person in clothes for the season and the weather:

```gdscript
_people.place(self, _people.dressed(who, "autumn", "rain"), Vector3.ZERO)
```

What changes is the `weather` table in `people.json`. In the rain everyone has a hood and a short
cape in the family's colour. In winter they have a scarf, mittens, long sleeves and a sheepskin,
and whoever had a straw hat or nothing on their head gets a woolly hat. Straw hats come out in
spring and summer only. Trades keep their own hat, apron and tools. In the look test people change
when you press S or W, and `shots/small_village_people_rain.jpg` and `_winter.jpg` show it.

**The handed-down cloak** goes from parent to child, and each of them sews on a patch in their family's
colour. Adults and elders have one, and it's worn in place of the sheepskin and the cape:

```gdscript
{"trade": "farmer", "family": "green", "cloak": ["orange", "green"]}     # the first patch first
```

Only the last four show. Give somebody a `cloak` on cold days only. Whoever puts parts on by hand, as the
app's wardrobe does, calls `_people.sew_on(meshes, who)` after it, or all patches have the wearer's colour.

Anyone can hold anything from `items.py`, whatever their trade, or wear a wreath:

```gdscript
{"trade": "", "with": "none", "pose": "carry", "item": {"model": "food", "parts": ["basket", "fish"]}}
```

## Let them move

With `doing` in place of `pose`, a villager moves. The words are the game's own (issue 382): walk,
carry, chop, dig, gather, fish, plant, harvest, build, craft, tend, talk, think, eat, sit, sleep,
rest_ill, mourn, celebrate and play. And the ones from issue 444: dance, feed, lead_animal, warm_up,
hold_baby, teach, shovel_snow, comb_beach, fetch_water and row. There are five more ways to walk: run,
walk_cane, limp, walk_tired and walk_grumpy. `watch_boats` is for the evening after a funeral.

```gdscript
var ann := _people.place(self, {"trade": "farmer", "doing": "plant", "start": 0.3}, Vector3.ZERO)
_people.moves.play(ann, "walk", "adult")
```

- They hold what the work needs, unless `with` says otherwise. Asleep, ill or mourning they wear no
  hat, and their eyes are shut (`lids`). Those parts are picked when they're placed: `moves.play`
  changes only the movement, over a quarter of a second. To or from the knees, a seat or lying down
  it's half a second. It may be cut off at any moment.
- A word without a movement makes them `stand` there quietly, and the log says so once. `stand` is
  also for anybody with nothing to do.
- `away` in `moves.json` is how far an adult stands from the middle of what they work at. Multiply
  it by `Poser.size_of` for the others. For `chop` it's from the bark of a tree, so the blade bites
  about 7 centimetres deep. A chopping block is low, and its middle is 18 centimetres closer.
- The sickle, the seed bag and the bread belong to no trade: harvest, plant and eat bring them.
- The shovel, the rope, the oars and the baby come the same way. After `fetch_water` they go home with
  `{"doing": "carry", "with": "bucket"}`: any work can have `"with": "bucket"`. Only adults and
  elders hold a baby. A child who's told to just stands.
- `fetch_water` is for the `work` spot at the front of the well, facing it: the rope goes over the
  rim there. `row` is for a seat in the boat, with the back to the bow, and the boat's own `oars`
  hidden. `feed` throws to the left and in front, so the animals belong about 0.8 metres ahead.
- `lead_animal` is a walk with one hand behind. The animal walks about a metre behind them, and
  `Lead.tie(models, person, animal)` puts a rope between the hand and its neck. `Lead.untie(person)`
  takes it away, and so does the animal's end.
- `run` is for children, and for anybody who gets out of the rain. `walk_cane` brings the stick, `limp`
  is for whoever is hurt, `walk_tired` for the evening, and `walk_grumpy` for an order they don't
  like. All of them go without a tool, because it would be in the way of a hat. The smallest
  children have no stick.
- `start` is how far in they begin, from 0 to 1. Without it, it comes from where they stand, so a
  crowd isn't in step.
- `moves.metres` says how far one round of any walk goes for each size. An adult's
  own pace is 0.54 metres a second, 0.36 with a load and 0.43 with an animal. A run is 1.24, a stomp 0.58, and
  with a cane, a limp or tired it's about 0.35. `moves.pace` plays it as fast as the game
  moves them, so their feet don't slide. It stops at twice their own pace: in fast time feet slide
  a little, but legs are never a blur.
- On a hill, give `moves.stand_on` a function with the ground's height. Legs then get a little
  longer or shorter. It's right to 3 centimetres on 20 degrees and on a step of 10 centimetres.
- `sit` and `eat` are for a seat: put them at its height (0.42 for the bench), and
  say how high it is with `seat`. On a low crate or on the ground (0) their legs lie ahead. `sleep` and
  `rest_ill` lie with the head away from where the villager faces, about 1.1 metres long.
- Nobody leaves their place by themselves: the game moves them.

`moves.json` has a few moments for each movement, in the same words as the poses. `Moves` makes an
ordinary Godot animation of it, once for each size of body, so everybody shares it. A new movement
needs no code. `godot --headless --path art/look_test res://moves.tscn --quit-after 5` tries each
one on every body: no feet in the ground, no jump at the end, and hands that get where they should.
It also cuts every movement off and goes on with every other one, and tries slopes and steps. What
goes through what is for `checks/through.py`, which says at its top how to run it.

## Small life, water and traces

`godot --path art/look_test res://life.tscn` shows all of it: R for rain, N for the next hour, W for winter.
Without a window (`--headless ... --quit-after 5`) it checks that birds never jump or go into the
ground, and that there are never more than two kinds at once. How each one is used stands at the top
of its script. In short:

- **Each kind is one mesh, one material and one draw,** and has no meaning for the game. The graphics
  card moves butterflies, bees, fireflies and fish by itself. Only birds and prints need a script.
- **What's out** says `SmallLife.who(season, minute, weather, is_fast)`. Give that to `show()` every
  frame, and to the flocks as `is_out`. Everything comes and goes over 4 seconds. In fast time
  and in the rain nothing is out.
- **Few of them:** 3 or 4 butterflies for a drift of flowers, a flock of 4 or 5 birds with 3 or
  more places to fly between. Put them on open ground, not inside a house.
- **Bees and butterflies take turns:** `life.bees(places)` gets the same places as
  `life.butterflies(places)`. Bees are out until late morning, butterflies after that.
- **Fish that jump:** `life.fish(places)`, with places on the surface of the sea, at least 3.5 m from
  any shore. Each one jumps every 14 seconds, never twice in the same spot, early in the morning
  and in the evening. Its rings come with it. 4 to 6 around the whole island are enough.
- **Water** finds the shore by itself, from the depth of the picture. It needs `recolor()` when the
  season changes, and `shine()` for the sun: 1 on a clear day, 0 at night and under clouds.
- **Puddles** are drawn by the ground's own shader. `level` should rise in the rain and sink slowly
  afterwards.
- **Prints** need somebody's place now and then, and how soft it is there: 1 in snow and mud.

## Light and depth

Sunny, but with real shade (decision 0064). The numbers are at the top of `mood.gd`:

- `sun` and `shade` are how bright light and shade are. What lies between them is the depth: closer
  together looks flat, further apart looks gloomy. Rain gets more shade light, so it's grey and not dark.
- `cool` is how blue the shade is, for the contrast with the warm sun.
- **The sky lights the shade**, so `shade` goes to `shade_strength` in `sky.gdshader`. Godot doesn't look
  at `ambient_light_energy` when the light comes from the sky. A test in `test_daylight.gd` watches this.
- The foot of everything that isn't a person or an animal gets damp and dirty, a hand or two high
  (`painted.gdshaderinc`). It follows the land, so it's right on a slope and on a rising hill too.

The game's own ground is `sim/client/look/shaders/island.gdshader`. `relief` (0 to 1) is how deep its
surface looks. It only changes how light falls, not the land itself: paths look 9 cm lower than the
grass, but feet and houses stand where they always did. Gravel and grain are only there close by.

## Streams and floods

`godot --path art/look_test res://inland.tscn` shows both: F for the flood, B for a new stream, N for the
next hour, W for winter. Without a window it checks them.

```gdscript
var streams := Streams.new(cells, 2.0, height_at, island_radius)   # the cells' middles, in any order
height = streams.dug(Vector2(x, z), height)                        # for every point of the ground
if streams.off(Vector2(x, z)) < 0.6: ...                           # nothing grows or stands here

var water := StreamWater.new(_palette, _models)
water.show_streams(streams, dug_height_at)
water.run()                                                        # only for a new one: it comes down its bed

var flood := FloodWater.new(_palette, _models)
flood.show_flood(cells, 2.0, height_at, at_once)                   # no cells when it's over
flood.pass_time(minutes, delta)                                    # with every frame
```

- **A stream** is about 1.1 m wide at its spring and 1.9 m at the sea. It never runs uphill, wanders a
  little inside its cells, and a second one flows into it. The steeper it is, the whiter it gets.
- **Where a hill cuts it off**, it ends in a small pool, and goes on from a new spring on the other side. A
  single cell between two hills isn't drawn.
- **Its bed is part of the ground.** Whoever stands on the dug ground wades, without anything else to do.
- **A flood** follows the land, a hand or two deep, so that the smallest children can wade and the tips of
  the grass look out. It takes 3 hours of the game to rise and 5 to fall, and at least 4 seconds.
- `at_once` is for somebody who has only just come: the flood is already there.
- Both need `recolor()` when the season changes. `StreamWater.shine()` gets the same brightness as the sea.
- What still water mirrors is `sky_light`, one of the shared shader values. `Mood` sets it.

## Gestures

A gesture is short, plays once on top of what somebody is doing, and then they go on. The words are
the game's (issue 382): wave, nod, shake_head, laugh, shrug, point, argue, hug, hold_hands, propose,
kiss, look_up, cheer, duck, sulk, shiver, cough, wipe_brow, yawn and stumble. Two more are for when
the god does something close by: `smile_up` for whoever trusts him, `flinch` for whoever fears him.
With `let_go`, somebody who kneels at the water gives a lantern boat a push.

```gdscript
_people.gestures.play(ann, "wave", "adult")

# Two people: where they stand and which way they face, and then each makes it with the other.
var places := _people.gestures.places("hug", ann, tom)   # [[place, turn], [place, turn]]
_people.gestures.play(ann, "hug", "adult", tom)
_people.gestures.play(tom, "hug", "elder", ann)
```

- It works while they stand, walk, sit, carry or work. A full hand stays where it is: with a tool in
  the right hand they wave with the left, and with both hands full only the head and the back move.
  Someone working with a tool stops for as long as it takes. Lying ill they can `cough`, `shiver`
  and `yawn`. Asleep, nothing happens.
- `propose`, `cheer`, `duck`, `sulk` and `stumble` use the legs, but only of somebody who stands still.
- It may be cut off at any moment: by another gesture, by `gestures.stop` or by another movement.
- `hug`, `kiss`, `propose` and `hold_hands` are for two, and `argue` is better with two. The game has to
  move them to their `places` first. A child is hugged lower down. **`kiss` and `propose` are only for
  adults and elders with each other**: with a child, `play` does nothing. When
  one of them leaves, the other lets go. Whoever is proposed to can `nod` or `shake_head`.
- An unknown word does nothing, and the log says so once.
- It goes at the pace of the movement's player only when that's paused: then it waits.

`gestures.json` is written like `moves.json`. `hands` says how many it needs, `whole` that it uses the
legs, `pair` that two people stand face to `face` or `side` by side, `apart` how far, and `starts` how
long the arms take to get there. `grown` keeps one from children. The same command as for the movements checks every gesture on every
body: nothing jumps, feet stay on the ground, and heads aren't in each other.

## How people stand by each other

A stance lies on top of what somebody does for as long as it's so (issue 532). The words are friend,
couple, rival, grief and comfort.

```gdscript
# Where they stand and which way they face, and then each holds it with the other.
var places := _people.stances.places("friend", ann, tom)   # [[place, turn], [place, turn]]
_people.stances.hold(ann, "friend", tom)
_people.stances.hold(tom, "friend", ann)

_people.stances.hold(ann, "")   # lets go of it
```

- **friend:** they look at each other now and then, while they talk, work, sit or walk.
- **couple:** closer, longer looks and a blush. **Only for adults and elders with each other**: with a
  child, `hold` does nothing.
- **rival:** further apart, half turned away, arms folded, a look from the side when the other
  isn't looking.
- **grief:** a lowered head, with or without somebody. **comfort:** the hand of whoever stands by them
  lies on their arm. So one holds `comfort` and the other `grief`.
- **It may change at any moment**, also in the middle of a gesture or a step: everything goes there
  slowly. Call `hold` as often as you like, only a change does something. When the other one is gone,
  nobody keeps a hand in the air.
- `places` is where they'd stand best. The game walks them there. They also hold it from where they
  are, only a hand on an arm needs them that close.
- Full hands stay where they are, and arms fold only when somebody stands still. Asleep, nobody looks.
- Two on a bench sit at the model's own `seat` spots, with `doing: "sit"` and `seat: 0.42`, both
  holding `friend`.
- **A mouth** is only there while they smile (decision 0061). `Stances.has_mouths` turns them off.

`stances.json` is explained at the top of `stances.gd`. The command for the movements checks stances
too: nothing jumps, heads aren't in each other, the hand lies on the arm, and nothing stays behind.

## An open fire

```gdscript
var model := _models.place(self, "open_fire", at)
var fire := Fire.new(_palette)
model.add_child(fire)
fire.show_state("glowing")
```

It's `burning`, `glowing` or `cold`. `fire.gd` changes the model's parts itself, and adds what moves:
flames, coals, a little smoke and a light that flickers. `bright` is 1 by day and about 2 in the dark:
next to the sun more would bleach white clothes. In the dark the big one (`Fire.CAMP`) lights the
ground for about 14 metres, from above its tripod, and people around it throw shadows. Whoever does `warm_up` stands at a `work` spot, and
nobody, also no child, nearer than 0.75 metres to the middle, because the stones are there. Two fires
side by side don't flicker together.

`first_day.tscn` with `--night` shows the first night round it: `shots/first_night.jpg`.

## A wedding, a festival or a funeral

```gdscript
var days := BigDays.new(_models)
var feast := days.put_up(self, "festival", well, height_at)      # and feast.queue_free() afterwards
BigDays.hang(_models, self, "lanterns", from, to, 0.3)            # or "garland", or "pennants"
```

What stands where is in `big_days.json`, seen from the middle, which is the well or the grave. For
each day it has the things, the strings between them, places for lamps, and the people the pictures
have. A place for somebody is either a point, or a marked spot on one of the things: `[2, "seat_3"]`
is the third seat on the third thing, and `spot` says where that is.

- **How much room:** a wedding needs `room` (x, z, width and depth, seen from the middle). In a grown
  village the houses stand too near to the well for that. `small_wedding` is for there: it needs 5.2 by
  3.2 metres, has no benches, and guests stand in a half circle at its `stands` (x, z, and which way
  they look). Try the big one first, each way round, and then the small one.
- **On a slope:** `height_at(x, z)` gives the ground's height. Tables, benches and the stage stay level
  on the highest ground under them, and their legs go on below it. That's enough for ground that rises
  one metre in four. The check without a window tries every day on ground like that.
- **Strings** hang in a curve, over everyone's heads. `slack` is how far down the middle hangs.
- **Colours:** `paper_lantern`, `pennant` and `banner_cloth` have a part for each of `red`, `yellow`,
  `blue` and `green`. Show only one of them.
- **A funeral** has `fresh_grave`: earth, a ring of stones and a spade. Take it away with the rest when the
  funeral is over, and put `grave` in the same place. It has the same ring.
- **Later or gone:** the food on `long_table` and the flames of `candles` are parts of their own.
- **Wreaths** are `{"wreath": {"model": "wreath"}}` on a person. Under a hood they stay off.

**After a wedding** (`wedding_flags.gd`) strings of flags hang over the square for some days, in the
colours of the two families, from the well to the houses round it and from house to house.

- **It finds the places itself:** where a roof is high enough, nothing's in the way, no string crosses
  another, and the flags hang over everybody's head. Where the ground is too high, a pole with a cloth
  holds the string up halfway, a step beside the path. Where that doesn't help, there's no string.
- **Round a campfire** nothing is tied to the middle: the strings go round it from house to house.
- `show_share(share)` is how many of them hang, so they can go up and come down one by one.
- `WeddingFlags.garland(models, house, years)` hangs the garland round a married couple's door. It gets
  a few more leaves and flowers in every year, and comes farther down both sides, up to ten years. The
  fifth year brings red ribbons and the tenth yellow ones. It fits every house, also the long, the
  tiled and the grand ones.

`-- --day=after --shots=after,garland` makes its pictures.

**The well remembers** (`worn_well.gd`). Its rim wears down: dips where people lean on it, and a groove for
the rope. For every birth and every wedding a small sign is carved into the stones: a sprout, or two rings.

```gdscript
var worn := WornWell.new(_models, well)                # `well` is the model
well.add_child(worn)
worn.show_years(12.0)                                  # how old the village is
worn.show_signs(["birth", "wedding", "birth"])         # all of its history, oldest first
```

- Calling `show_years` once a year is enough, and `show_signs` when there's a new one. A sign stays where it
  is, and the next one comes beside it. There's room for 288. After that the oldest ones have worn away.
- `sign_at(point)` says which one is there, seen from the well, or -1. So a click can say who it was.
- The rim is as worn as it gets after 40 years, and the first years do the most.

**The stars that remember** (`remembered.gd`). Everybody who died has a small group of warm stars, in the
shape of what they did all their life: an axe, a fish, a key, wheat. Somebody without a trade has a heart, a
bird or a boat, and a child a kite.

```gdscript
var stars := Remembered.new(palette)
add_child(stars)
stars.show_dead([{"id": "hanne", "trade": "farmer", "partner": "jory", "age": 62}])   # the oldest first
stars.set_night(look["stars"])                         # every time the look changes
var id := stars.at(camera, mouse)                      # whose stars those are, or ""
stars.point_at(id)                                     # the lines between them show
var spot := stars.under(camera, id)                    # where their name goes on the screen
```

- The same people always have the same places, and a couple's stars are next to each other.
- `is_their_day` on somebody makes them brighter for that night, with thin lines, so that one finds them.
- There's room for 90. After that the oldest ones go out.
- Hills, roofs and the sky's small clouds stand in front of them.

`-- --day=stars --shots=stars_pointed --look=summer,clear,night` makes the picture.

**Lantern boats** (`lantern_boats.gd`) are for the evening after a funeral. Everybody who was there kneels
at the edge of the water and sets a small paper boat on it, with a band in the colour of their family. The
boats drift out, each at its own pace, and their lanterns go out one by one far away.

- `along_the_shore` gives each a place to kneel and a place for the boat, from the middle to both sides.
  About a metre of shore for each, and at most 40.
- While they're there they do `watch_boats`, and `let_go` in the moment when their boat appears: boat
  number i after `i * EVERY` game minutes.
- `go(minutes)` puts everything where it belongs, and nothing else counts. The last lantern is out after
  about two hours, and then `is_over` says so.

`-- --day=festival --shots=festival` saves `shots/festival.jpg`, and it's the same with `wedding`,
`small_wedding` and `funeral`. `--look=summer,clear,night` changes the hour, and `--rolling` makes the ground roll.

## A farewell

`-- --day=farewell --shots=farewell_page --look=summer,clear,dusk` makes `shots/farewell.jpg`.

Somebody old sits down in the evening and falls asleep. A warm light grows on their chest, goes up over
the roofs and flies to where their own stars are. They turn to light and fade. Only their hat stays on
the seat, or their cane when they wear nothing that can lie there. That's 14 seconds.

```gdscript
_stars.expect(id)                               # they stay dark until the light is there
_stars.show_dead(dead)                          # now they have a place in the sky
var farewell := Farewell.new(people, palette)
village.add_child(farewell)
farewell.begin(person, who, _stars.ways[id])    # they already sit and do `drift_off`
farewell.arrived.connect(_stars.welcome.bind(id))
```

- Without a bench give `begin` and `leave` the height of the seat too, 0 on the ground: a cane leans on a
  bench, and stands in the ground beside somebody who sits low, so the grass doesn't hide it.
- **Let the person be until `Farewell.FADED_AT`** seconds have passed. After that they're hidden, and can go.
- **Whoever is within `NOTICED_WITHIN` metres** makes the gesture `look_up` at `NOTICED_AT` seconds.
- **Keep the farewell until the funeral**, because the hat is in it. When the app opens in between, `leave()`
  puts only the hat there: place the person as they sat, call it, and take the person away again.
- **In a bed:** `begin_at(top_of_the_roof, way)` has only the light. In a storm there's no star to fly to, so
  leave `way` out, and it's gone high up in the sky.
- In fast speed only `leave()`: 14 seconds are hours then.

## Gifts, blessings and healing

**Whatever the god does comes with the same soft light from above (`ray.gd`)**, so people learn what it
means: on a gift, on a blessing, and on somebody who gets well.

```gdscript
var gift := _models.place(self, "gift_crate", spot, turn)     # or "gift_sack", or "gift_bundle"
BigDays.show_only(gift, ["closed"])
gift.add_child(Landing.new(_palette))                         # it comes down and stands at `spot`
BigDays.show_only(gift, ["open", "food"])                     # later: or "wood", "stone", "tool"

var blessing := Blessing.new(_palette, Vector3(0.7, 1.2, 0.7))   # as wide, high and deep as what's blessed
person.add_child(blessing)                                       # it takes itself away

forest.add_child(Growing.new(_palette, trees_and_bushes))        # they come out of the ground
person.add_child(Healing.new(_palette, 1.1))                     # somebody gets well; 1.1 is how high they are

var glimmer := Glimmer.new(_palette, Vector3(7.0, 0.8, 6.0))     # as long as a field or a site stays blessed
field.add_child(glimmer)
glimmer.end()                                                    # it fades and takes itself away
```

- **All three gifts** have the same sign, a red ribbon and a small sun, so people know who sent them.
  The sun glows a little in the dark. Every gift can hold every kind of thing.
- **A landing** takes 2.6 seconds. The gift touches the ground after 0.8, gives a little, blows some
  dust away, and stands exactly where it was put. People nearby can `look_up` meanwhile. In winter it blows
  up snow, and wet ground gives hardly any dust.
- **A blessing** takes 5 seconds: the light comes, small lights rise, and it goes. Around a person or a
  house the lights rise beside them, over a field everywhere. It never flashes and has no lamp of its
  own. For a field, give its size and a height of 0.9.
- **A forest** takes 2.8 seconds. The plants come one after the other, from the middle outward, each with a
  puff of earth: a thin trunk shoots up, and the crown opens from below. Give it only what can be seen (no
  stumps), and only for a forest that has just been planted. `Growing` counts up `grown`, an instance
  parameter of `painted.gdshader` and `leaf.gdshader` that's 1 for everything else.
- **Healing** takes 4.5 seconds: small green-gold lights and a few petals go round somebody from their feet
  to over their head. It goes with them when they walk.
- **What stays** (`glimmer.gd`): 5 to 14 small lights come up now and then for as long as the blessing
  lasts. Quiet enough to forget about, and only drawn within 60 metres.
- All of them go by real seconds. In fast speed the game can leave them out.
- `stop_at(seconds)` holds one moment for a picture.

`-- --day=gifts --shots=gifts` saves `shots/gifts.jpg`.

## Weather that he makes, omens and dreams

```gdscript
_mood.gather()              # rain, snow or a storm: clouds close in from the horizon until they meet overhead
_mood.part()                # a clear sky: they open overhead and draw back
_mood.show_omen(true)       # strange lights in the sky, until `false`
var dream := Dream.new(_models, _palette)
house.add_child(dream)
dream.position.y = 4.6      # the ridge of the roof
dream.end()                 # they wake up
```

- **Clouds** take 10 seconds, or as many as you say. Call it when the look begins to change to the new
  weather, and let that take about as long, so that the land gets dark while the sky closes.
- **An omen** comes and goes in 8 seconds. It's bright at night, soft at dusk and pale by day, and still
  shines through the clouds of a storm. It says nothing about the weather or the hour: `Mood` adds it to any look.
- **A dream** is a small cloud with a moon on it and five stars around it. It has room beside most
  chimneys: move it along the ridge, away from the smoke.
- `hold(omen, clouds)` stops one moment of the sky for a picture, each from 0 to 1.

## Lightning

```gdscript
_mood.lightning.let(not model.is_fast())    # it flashes by itself while there's a storm
_mood.lightning.flashed.connect(
    func(_way: Vector3, metres: float) -> void: thunder_in(metres / Lightning.SOUND)
)
```

- **One soft swell** behind the clouds, over the hills: it rises in 0.16 seconds and fades in 1.5. There's
  never a second one within 14 seconds, so nothing flickers.
- **Only in a storm**, and not when it snows. `Mood` knows that from the look that it shows. It's off until
  `let(true)`, and in fast speed it has to be off.
- **`flashed`** comes when it's brightest, with the way there and how far it is: 700 to 3200 metres, so
  thunder follows after 2 to 9 seconds. Nearer than 2000 one sees a small bolt too, and it's brighter.
- **Most of them are where the camera looks.** `strike(way, metres)` makes one right now.

## His own lightning

```gdscript
var bolt := Bolt.new(_palette, _mood, "world and tick")    # the same key gives the same bolt
bolt.struck.connect(func() -> void: thunder())             # half a second later: it hits
add_child(bolt)
bolt.position = spot                                       # on the ground
camera_offset = Bolt.shake_at(seconds_since_struck, metres)    # to its side and up, in metres
materials.scorch([Bolt.mark(spot, minutes_since)])         # only in the game: every few minutes
```

- **Half a second before,** a small dark cloud gathers 24 metres over the spot and the sun gets darker.
- **One light, up once and down once,** within 0.6 seconds. It throws shadows. A second bolt within
  1.5 seconds is there, but doesn't light up the land, so that it can never flicker.
- **The bolt** stands for a third of a second. It's white with violet around it, to be seen before a bright sky.
- **Sparks, clods and smoke** take care of themselves, and the whole thing goes away after 8 seconds.
- **The scorch** stays for a day, and gets fainter from its second third on. The ground shows up to 8 of them and
  the thick grass is burnt away there. It comes from the spot and the minutes alone, so it's right after connecting too.
- In fast speed, only the scorch. `stop_at(seconds)` holds one moment.

`-- --day=strike --shots=strike --moment=0.1` saves `shots/strike.jpg`.

## A house that ages, and a store that fills up

```gdscript
var turn := 12.0
var house := _models.place(self, "house_03", spot, turn)
BigDays.show_only(house, ["foundation", "walls", "roof", "flowers"])   # brand new; add "worn" later
var age := _models.place(self, "house_age_03", spot, turn)             # the same number, place and turn
BigDays.show_only(age, ["old"])                                        # or "empty"

_models.place(self, "storehouse", spot, turn)                          # without its part `goods`
BigDays.show_only(_models.place(self, "stock_wood", spot, turn), ["half"])
```

- **A new house is clean.** `worn` has its first cracks, patches and moss, and is on every house after
  a while. An old one gets `house_age` over it: weathered straw, a mended roof, ivy, and a pole
  that holds up the wall. Its flowers stay.
- **`empty` is for a house where nobody lives:** boards over door and windows, a hole in the roof and
  high weeds. Hide `flowers` with it, and put out the light and the smoke. It has all that `old` has
  except the mended roof and the pole, so only one of them shows.
- **Every roof is golden** when it's new (decision 0054). Grey straw comes with the years.
- **Stocks stand where the storehouse stands,** with the same turn: `stock_wood` along its left wall,
  `stock_stone` along the right one, `stock_food` at the door. Each is `low`, `half` or `full`, or
  isn't there at all. A store can have all three, and the door stays free.
- **`stock_food` stands in for the storehouse's part `goods`,** so hide that one with it.
- **`woodpile`** has the same three states on top of its `body`.

## Let the animals move

Animals have `doing` too. All of them `stand`, `walk`, `run`, `eat`, `lie` and `sleep`. A chicken can
also `scratch` and `flap`, a goose `hiss` and `stretch`, a sheep `shake`, a dog `sit`, `wag` and
`bark`, a cat `sit`, `wash` and `stretch`, and a rat `sniff`.

```gdscript
var rex := _animals.place(self, {"kind": "dog", "coat": 1, "doing": "wag"}, Vector3.ZERO)
_animals.moves.pace(rex, "dog", "run", 1.5)          # as fast as the game moves it, in metres a second
_animals.stand_on(rex, "dog", _ground_at, 40.0)      # at its height, facing 40 degrees, leaning with the hill
```

- A change takes a fifth of a second, and half a second to lie down or get up. It may be cut off at
  any moment: `Paws` keeps the feet out of the ground. Asleep, their eyes shut by themselves.
- An unknown word makes it `stand`, and the log says so once. `start` is like a villager's.
- At night they get half the moonlight people get (`MOONLIT`): one finds them, but they don't glow.
- `animal_moves.json` has a list for all with `four` legs and one for all with `two`. Under a kind's own
  name is only what's different, or what only that kind does.

## Items

Each item in `content/items` has a model of the same name. Its part `carried` is what one person
carries, and `stack` is a pile of it on the ground: show one of them. `food` is a `basket`, plus
one of `berries`, `nuts`, `mushrooms`, `fish`, `crops` or `meat`.

## Windows, icons and portraits

`ui/draw.py` draws them all as SVG, in the palette's colours. After a change to it or to the palette:

```bash
uv run python art/look_test/ui/draw.py
godot --headless --path art/look_test --import
```

Icons in `powers/` are named after the files in `content/powers`: a crate with a red ribbon is a gift, and
the sun from above is a blessing. `omen` and `dream` wait for their files.

A new icon also needs `svg/scale=2.0` and `mipmaps/generate=true` in its `.import` file, here and in
the game, so that it's sharp when it's large and calm when it's small.

```gdscript
panel.add_theme_stylebox_override("panel", Frames.box("paper"))
Frames.dress(button, "button_yes")            # all four looks: normal, over, down and off
button.icon = Frames.icon("answers", "yes_light")
picture.texture = Frames.icon("items", "food")
```

- Frames that stretch: `paper` for a letter with an inner line, `note` for a page that's pinned up,
  `board` and `sign` of wood, `ribbon` for a name, `field` to type in, `rule` between two parts, and
  `button`, `button_yes` and `button_no`. `ui/frames.json` says how far the edges reach, and how much
  room there is inside.
- Parts that don't: `seal`, `pin`, and `ring` for a portrait.
- Icons are named by content id: `items`, `jobs` (the trades), `seasons` and `weather`. `speeds` has
  the panel's five and `days`, and `answers` has yes and no, dark for paper and light for a button.
  Something new without an icon gets a plain sack.
- On `board`, text goes in the `snow` colour, and on `paper` in dark brown.

**A photo** (`photo_frame.gd`) lies on a torn sheet of parchment. What grows in the season climbs round its
corners, his line and the date stand under it, and the god's seal is on it.

```gdscript
var frame := PhotoFrame.new(title_font)
frame.show_photo(photo, "autumn")                      # an Image of any size, wide or upright
frame.write("The first bread", "Autumn, day 4, year 2")
var whole: Image = await frame.picture(self)           # see-through round the edges, so save a PNG
```

- The photo keeps its own size, and the border comes on top: 1920x1080 becomes 2128x1400.
- A long line gets smaller letters, then a second row, and at last it's cut with "…". Without a line there's
  only the date.
- It's a `Control`, so it can also be shown in a window while he types. `write` draws it anew.

A portrait comes from the villager's own model, so it always has their clothes and hair:

```gdscript
var portrait := Portrait.new(palette)   # one for the whole app
add_child(portrait)
var model := people.place(portrait.stage, who, Vector3.ZERO)
var face := await portrait.take(model, who["size"])
add_child(Frames.face(face, 120))       # in its ring, 120 pixels wide
```

It has its own light, and night and weather don't reach it. Taking one draws a single extra
picture of 256 pixels, so keep it until the villager looks different.

## The next era

In the Renaissance old and new stand side by side (decision 0060), so both are made of the same
parts. `models/fine.py` has what's new: roof tiles, glass in lead, brick, cut stones and ivy.

- **Homes:** `house_tiled` to `house_tiled_08`. Number 5 is `house_05` rebuilt, with its shape,
  its door and its timbers, so a family that rebuilds still lives in the same house.
- **Their years:** `house_tiled_age` to `house_tiled_age_08` (`models/tiled_age.py`) lie over them as
  `house_age` lies over a thatched home, with the same states. `old` has darker tiles, moss, a
  patch of new ones and ivy, and `empty` a hole where the laths show, tiles in the grass and
  boards. In `models.json` they're the `house_age` of `renaissance`.
- **A family that rebuilds its home** (`models/rebuild.py`) gets `house_rebuild_03` over `house_03`,
  with the same place and turn. They live in it meanwhile, so the straw house stays, and only one
  of the states shows: `begun` in the first third, then `half`, then `nearly`. When it's done,
  `house_tiled_03` takes the place of both. Hide `worn` and `house_age` as soon as it begins. A
  ladder, the new tiles and a heap of the old straw stand on the side they work on, on the house's own ground.
- **`grand_house` and `print_shop`** (`models/grand.py`): one of each in a village, so they may
  have more triangles than a home (`landmark` in the tests).
- **`school` and `market_hall`** (`models/town.py`): one of each too. The school has a bell in its
  gable and a porch with benches: six `seat`s for children, 0.29 above the floor, and a `work`
  for the teacher in front of the slate. The market hall stands on arches, with a `work` behind
  each of its four stalls, and people can walk through it in both directions.
- **Glass** is a paint of its own. By day it shows the sky, each small pane a little different,
  and with a lamp lit behind it it glows like today's windows.
- **`dry` on a `kit.Building`** says how high its roof starts. Nothing below that gets snow.

`art/to_game.py` puts them under `renaissance` in `models.json` (its list `LATER`).

```bash
blender --background --factory-startup --python models/house_tiled.py -- models 1 8
blender --background --factory-startup --python models/tiled_age.py -- models 1 8
blender --background --factory-startup --python models/rebuild.py -- models 1 8
blender --background --factory-startup --python models/grand.py -- models
blender --background --factory-startup --python models/town.py -- models
godot --path sim -s "$PWD/tests/sim/village_show.gd" -- --half-new   # from the repo's root
```

**The clothes** (`models/finery.py`) are parts on the same bodies, so everybody can still do everything.
Give somebody an `era`, and `dressed()` in `people.gd` does the rest by the `eras` table in `people.json`:

```gdscript
{"trade": "farmer", "era": "renaissance"}                                    # a jerkin, or a bodice and skirt
{"trade": "farmer", "era": "renaissance", "fine": true}                      # for those who are well off
{"trade": "farmer", "era": "renaissance", "fine": true, "half_cape": true}   # a cape in place of the stripes
```

Fine clothes take the place of the apron and the hat of a trade, and what people hold still shows it. In
winter and in the rain the ruff and the cape stay at home. `shots/sheet_finery.jpg` shows them all.

## Made with

- Godot 4.7.2, Forward+ renderer. The soft darkening where things touch (SSAO)
  needs Forward+.
- Blender 5.3.1. To rebuild a model, from this folder:
  `blender --background --factory-startup --python models/house.py -- models 1 8`
- Everything is our own work. No outside assets.
