# Look test

One small scene that shows what god-world looks like (#323), by
[the art bible](../../docs/art-bible.md). It's a Godot project of its own, and
nothing in `sim/` uses it.

**What it shows:** a thatched house, trees, two villagers, a yard and a garden, in four
seasons, three kinds of weather and three times of day. It's always the same set of
models. `--village` adds 29 more homes.

## Run it

```bash
godot --path art/look_test                              # look around
godot --path art/look_test -- --shots                   # saves shots/*.jpg and prints frame times
godot --path art/look_test -- --village --shots         # the picture of the village
godot --path art/look_test -- --village --times=village # frame times in six kinds of weather
```

Keys: 1 to 5 change the view, S the season, W the weather, T the time of day, and Space
steps through all of them. More arguments: `--look=winter,storm,night`,
`--house=house_03`, `--gold` (roofs in golden straw) and `--clay` (shapes only).

The pictures and times need a graphics card, so they don't work with `--headless`.

Tests: `tests/art/smoke.sh` loads the scene headless. `pytest tests/art` checks
`palette.json` against the art bible, and that every model fits the game: its name, size,
parts, spots, levels of detail, paints and number of triangles.

## Frame times

On Graeson's PC (RTX 4060 Ti), 1920 by 1080, 4x MSAA, shadows on, 400 frames each. In
view: 30 different houses, 31 people and 265 trees. The goal is under 8 ms.

| Season, weather, time | ms a frame |
| --- | --- |
| summer, clear, noon | 5.03 |
| summer, storm, noon | 5.20 |
| summer, clear, night | 5.23 |
| autumn, storm, night | 5.20 |
| winter, clear, noon | 4.72 |
| winter, storm, night | 4.86 |

Six houses are in git. The other 24 are built for this test only, because each is 1 MB:
`models/house.py -- models 7 30`. With only six built, the village repeats them.

## What's here

| File | What it is |
| --- | --- |
| `palette.json` | Every colour, the art bible's. `order` is each paint's column in the palette texture: only ever add to its end |
| `look_test.gd` | The scene: ground, house, yard, trees, village, views |
| `model_set.gd` | Puts a model in the scene: paint, levels of detail, wind |
| `mood.gd` | Season, weather and time of day: numbers and colours that blend |
| `paints.gd` | The two materials everything shares, and the palette texture they read |
| `weather_fall.gd` | Rain, snow, petals and falling leaves |
| `scatter.gd` | Where the grass, flowers, bushes and stones go |
| `shapes.gd` | The ground's shape |
| `models/` | The models: a `.py` script makes each `.glb`, from the parts in `kit.py`. `shell.py` has walls, roofs, doors and windows for every building |
| `models/models.json` | What each model is, for the check |
| `shaders/` | The painted feel (`paint.gdshaderinc`), shared by the models and the ground, and the sky |
| `shots/` | The latest pictures |

## Make a model

A script builds from `kit.Building(name)`: `.part("walls")` starts a part, `.spot("door", ...)`
marks a place, and `.finish(folder, budget=...)` writes the three levels of detail. Add the
model to `models.json`, and the check tells you what doesn't fit.

## Made with

- Godot 4.7.2, Forward+ renderer. The soft darkening where things touch (SSAO)
  needs Forward+.
- Blender 5.3.1. To rebuild a model, from this folder:
  `blender --background --factory-startup --python models/house.py -- models 1 6`
- Everything is our own work. No outside assets.
