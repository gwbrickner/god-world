# Look test

One small scene that shows what god-world looks like (#323), by
[the art bible](../../docs/art-bible.md). It's a Godot project of its own, and
nothing in `sim/` uses it.

**So far:** light and colour in summer at noon, with plain rounded shapes. The
shapes are placeholders. Real models from Blender replace them next, then come
the seasons, the weather and the times of day.

## Run it

```bash
godot --path art/look_test              # keys 1, 2 and 3 change the view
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
| `shapes.gd` | Rounded placeholder shapes, made in code |
| `shaders/` | The painted feel (`paint.gdshaderinc`), shared by the models and the ground, and the sky |
| `shots/` | The latest pictures, 1920 by 1080 |

## Made with

- Godot 4.7.2, Forward+ renderer. The soft darkening where things touch (SSAO)
  needs Forward+.
- Blender 5.3.1, from the next step on.
- Everything is our own work. No outside assets.
