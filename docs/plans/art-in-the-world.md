# How the art becomes the world

Written by lead in the night of 2026-12-22, for the artist and the builder. Graeson: "make sure that the models are easily reusable and stuff, obviously we have to think abt how this will all fit together in the actual game world later." The look is in `docs/art-bible.md`, the whole game in `docs/plans/how-it-fits-together.md`.

**The idea in one line:** the sim says what is true, the app shows it with models, and rules decide everything the sim doesn't say. Nobody places a barrel by hand, and the same world always looks the same.

## 1. From a thing in the game to a model

- Models live in `sim/models/<era>/<id>.glb`, with variants `<id>_02.glb` and so on. `content/buildings/bakery.json` already points to `res://models/medieval/bakery.glb`.
- A small **model library** in the app finds a model by its content id. It looks in the world's era, then in the era before. If there's none, it draws today's plain box. So art can arrive one model at a time, and the game always runs.
- **Which variant:** the content file lists a building's models. The sim picks one when the building goes up and saves it with the place, so a house keeps its face forever, also when more variants are added later.
- **Six to eight variants per set,** no more, because every file stays in the public repo for good. The app adds variety from the shared palette: doors, shutters, cloth, and a lighter or darker roof.
- Each model gets a simple box from its size, so that the mouse can hit it.
- The look test's shared pieces (paint shader, palette, light, sky, seasons, falling snow and rain) move from `art/look_test/` to `sim/client/look/`. The scripts that make models stay in `art/`. The look test then uses the game's own files, so the two can't drift apart.

## 2. Buildings

| The sim says | The app shows |
| --- | --- |
| a project with `stage` and `progress` | the parts named like the stages, up to the current one. Inside a stage a line moves up the part and the shader hides everything above it, so that stones and straw appear from the bottom. Scaffolding stands around it |
| `missing` materials | the pile of wood or stone next to it, smaller or empty |
| a finished building | the whole model |
| `hearth`, `lamp` | smoke at the `smoke` spot, warm windows at the `light` spots |
| a field's `state` | the part `empty`, `planted`, `growing` or `ripe` |
| `resources` at a place | `full`, `half` or `empty` |
| the techs `timber_framing`, `masonry`, `roof_tiles` | the neater set, for new and repaired houses only. The place saves the look it was built with, and older saves get the plain one |

The door looks towards the well, turned in steps of 90 degrees so that the footprint stays right.

## 3. The island

- **Ground:** one mesh made from the ground grid (2 by 2 metres). Soft hills, a beach at the edge, the sea around it. Everything stands on `height(x, z)`. Positions stay flat in the sim.
- **Colour:** the look test's ground shader, with patches of two or three greens. It reads the grid too: trodden cells turn to earth and then to a path, water cells to a stream.
- **Paths** aren't drawn by anyone. They appear where people walk. On the first days there are none, and after a season the way to the well is a real path. Stones along it come with the neater houses.
- **Until the grid exists** the app draws a flat island with the same shader, and earth around doors.
- **Plants** (grass, flowers, bushes, single trees) are scattered by the world's seed: more at the edges, fewer near doors, none on paths, buildings, fields or graves.

## 4. Yard things, by rule

A house where somebody lives gets four to eight things, by a fixed rule from its id and who lives there (`sim/client/yard.gd`, #556). Up to six small ones stand around its walls, no more than 0.8 m out, so nobody walks through them. A washing line and a vegetable patch need ground of their own. They get it beside or behind the house, where there's no path, door, field, tree, building or building site, and are left out where there's no room.

The square around the well has benches, barrels, crates, flowers and a washing line (`sim/client/square.gd`). They only stand in the gaps between the straight ways from the well to every door. The store and the well get a few barrels and crates at their walls.

| Thing | When |
| --- | --- |
| flowers at the front corners | spring and summer, the same kind for a family wherever it lives |
| woodpile, chopping block | a woodcutter or builder lives here, or it's autumn or winter |
| a net, a row of drying fish | a fisher |
| sacks, a hoe and a fork, a basket of the harvest | a farmer |
| baskets with what the season has | a gatherer |
| yarrow and fern, a basket, herbs hung to dry | a healer |
| books on a table | a scholar |
| loaves and flour | a baker |
| a cloth in the family's colour beside the door | every family |
| an empty cart | a store |
| stone blocks | a stonecutter |
| a rack of tools | a toolmaker |
| two candles beside the door | somebody who lives here mourns |
| washing line | two or more people. As many pieces as people, and none in rain and snow |
| barrel, crates | always possible |
| bench | an old person lives here. Always possible for others |
| flower box | spring to autumn. Empty in winter |
| vegetable patch | about half of all houses. Bigger and with a fence for a family with a child |
| toys: a ball, a wooden horse | a child from 1 to 12 |
| an heirloom on the bench or wall | once #348 exists |

A new house gets one more of these each day. A house nobody lives in has none of it, with weeds at the door. That tells a story without a word.

## 5. People

- **One kit:** four bodies (small child, child, adult, elder), clothes per trade, skin and hair, one tool. Put together in the app, not 100 finished models, and joined into one mesh once, when the person is made. Skin, hair and family colour are columns in the palette, so they need no meshes of their own.
- **Which body** comes from the age, **clothes and tool** from the trade, **skin and hair** from the sim, because children take after their parents. **The family colour** is on the scarf or the hat band, the same as on the panel, so you can tell families apart from far away.
- **What they do** comes from `doing`, one fixed word, and `carrying`. Text like "carrying 5 baskets of food to the store" is for reading and may change any time, so no animation may depend on it.

| `doing` | Animation |
| --- | --- |
| `walk`, `carry` | walk, walk with a load |
| `chop`, `dig`, `gather`, `fish`, `plant`, `harvest`, `build`, `craft`, `tend` | one work loop each, with the right tool |
| `talk`, `think`, `eat`, `sit` | standing or sitting |
| `sleep` | not drawn: they're inside, and the lamp goes out |
| `rest_ill`, `mourn`, `celebrate`, `play` | their own |

About 20 short loops, on one skeleton per body size. For each, the first version may be simple.

- **Someone inside a house isn't drawn.** Today everyone at home stands at the wall.
- **Names** show only near the mouse, or for the selected person. No more labels over everything.
- **Speech:** a small bubble with a sign (a fish, a heart, a storm cloud) while two people talk, so you can see from above that something's going on. The words are in the card.

## 6. Seasons, weather, time of day

Three numbers (season, weather, hour) blend the shared palette, as the look test does now. The app gets the season and hour from the game's clock, and the weather from the sky message. In fast speed the light would flicker, so the app blends over at least 1 second, and above a certain speed it keeps the light at noon.

**Weather shows on people:** a hood in the rain, a scarf and fur in winter, straw hats only in the warm half of the year.

## 7. Keeping it smooth

**Goal:** 30 houses, 30 people and 200 trees in one view, under 8 ms a frame at 1080p on his PC, shadows included. **Measured on 2026-12-22 (#390):** 30 different houses, 31 people and 265 trees take 4.7 to 5.2 ms, in summer, storm, snow and night. That's without animation, water and the app's windows, and with two kinds of people, so measure again when people move. What keeps it there:

- **Levels of detail** in every model. Close, middle, far, by the art bible's budget.
- **One draw for many:** grass, flowers and small plants as MultiMesh, in squares of 14 metres so that what's out of view is skipped. Not trees: Godot switches the level of detail for a whole MultiMesh, and each tree needs its own.
- **Few materials.** All models share the painted material, with colours in the mesh.
- **Shadows** from big things only, up to 80 metres. Grass throws none.
- **People:** beyond 60 metres a body without fingers and folds, and half the animation steps.
- **A setting** with three steps for weaker PCs.
- **The 30-house test** in the look test is the gate. The numbers stay in the README, and get measured again with each set of models.

## 8. Sound

Later, but it hangs on the same things: `happenings` have a place, so a bell or a hammer sounds from there. `doing` gives the work sounds, the sky gives rain and wind, the season and hour choose birds, crickets and music. Made-up voices play while two people talk and the camera is near. So it needs no new messages.

## 9. What the phone's map takes over

The same palette, season colours, ground grid (hills as soft shading, worn paths) and family colours, drawn in ink on parchment as decided in 0044 and 0047. Buildings are small drawings of the same models, seen from above at an angle, made by a script from the `.glb` files, so nobody draws them twice.

## 10. The order

| Step | Who | Needs |
| --- | --- | --- |
| 1. The kit: parts, spots, levels of detail, the check | artist | now, on #323 |
| 2. The 30-house test | artist | 1 |
| 3. Buildings, then places | artist | 2, #375 |
| 4. The model library, boxes as the fallback, building stages | builder | 1, and the stack merged |
| 5. Look, light, seasons and hours in the app | builder, with the artist's files | 4 |
| 6. `doing`, `carrying`, `looks`: contract, then sim | lead, then builder | the stack merged |
| 7. People from the kit, with the first five animations | artist, then builder | 6 |
| 8. Yard things by rule, plants, people inside houses | builder | 4, 7 |
| 9. The ground grid: sim, message, ground mesh, worn paths | builder | #344 |
| 10. Weather in the app | builder | #344 |
| 11. The map drawings, sound | later | 4, happenings |

Each step can be seen in the app when it's done, and the artist looks at each one on the real PC (#371).

## What could go wrong

- **Too much of the same.** Thirty houses from one script can still look like one house. The 30-house picture has to pass the test "can I tell three of them apart from above?"
- **The app gets slow bit by bit.** That's why every set of models is measured.
- **Two looks:** the look test and the game. Sharing files from step 5 on is the cure.
- **Damage.** If storms can hurt houses one day, models need a damaged state. Nothing decided needs it yet.
- **Detail nobody sees.** He mostly looks from above, so each contact sheet has a picture from that height.
