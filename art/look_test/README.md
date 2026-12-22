# Look test

One small scene that shows what god-world looks like (#323), by
[the art bible](../../docs/art-bible.md). It's a Godot project of its own, and
nothing in `sim/` uses it.

**So far:** a thatched cottage, trees, two villagers, a yard and a garden, in four
seasons, three kinds of weather and three times of day. It's always the same set of models.

## Run it

```bash
godot --path art/look_test              # keys 1 to 4 change the view, S the season, W the weather, T the time of day, and Space steps through all of them
godot --path art/look_test -- --shots   # saves shots/*.jpg and prints frame times
```

The pictures need a graphics card, so `--shots` doesn't work with `--headless`.

Tests: `tests/art/smoke.sh` loads the scene headless, and `pytest tests/art` checks
`palette.json` against the art bible.

## What's here

| File | What it is |
| --- | --- |
| `palette.json` | Every colour. The art bible's, plus the four that light the scene |
| `look_test.gd` | The scene: light, ground, house, trees, villager, views |
| `mood.gd` | Season, weather and time of day: numbers and colours that blend |
| `paints.gd` | One painted material for each palette colour |
| `weather_fall.gd` | Rain, snow, petals and falling leaves |
| `scatter.gd` | Where the grass, flowers and stones go |
| `shapes.gd` | The ground's shape |
| `models/` | The models: a `.py` script makes each `.glb`, from the parts in `kit.py` |
| `shaders/` | The painted feel (`paint.gdshaderinc`), shared by the models and the ground, and the sky |
| `shots/` | The latest pictures, 1920 by 1080 |

## Made with

- Godot 4.7.2, Forward+ renderer. The soft darkening where things touch (SSAO)
  needs Forward+.
- Blender 5.3.1. To rebuild a model, from this folder:
  `blender --background --factory-startup --python models/cottage.py -- models`
- Everything is our own work. No outside assets.
