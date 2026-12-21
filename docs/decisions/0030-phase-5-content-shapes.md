# 0030: Phase 5 content shapes (buildings, jobs, recipes, economy)

- **Date:** 2026-12-21
- **Decided by:** lead (schemas are lead's), built on decision 0028

## Decision

- **Buildings** (`schemas/building.schema.json`, replacing the example): `label`, `cost` (items taken from stores as work goes on), `build_hours` (builder-hours in all), `workers` (most builders at once), `footprint` (metres), `stages` (each an equal share of the hours) and `place`, the place it becomes: `provides`, and optionally `stores`, `beds`, `spoil_factor`, `recipes`. `model` is optional until phase 9. A building with any `requires_tech` isn't offered until phase 8, so the bakery stays as an example.
- **Phase 5 buildings:** house (40 wood, 10 stone, 24 h, 4 beds), storehouse (30 wood, 10 stone, 16 h), drying rack (10 wood, 10 fibre, 4 h, food spoils at 0.2 of the rate), workshop (30 wood, 15 stone, 10 clay, 20 h, makes tools).
- **Jobs** (`content/jobs/`): `kind` gather (with `items`), build or craft (with `recipes`). Woodcutter, stone cutter (stone, clay, ore), gatherer (food, fibre), builder, toolmaker.
- **Job traits** (for #198): when the village's needs have decided which jobs to fill, the people highest in the job's `trait` get them: woodcutter brave, stone cutter driven, gatherer curious, builder kind, toolmaker curious. Ties go to whoever had the job yesterday, then by id.
- **Pushback:** `pushback.cost.leaves_work` 0.2, for an order that takes someone from their work during work hours.
- **Recipes** (`content/recipes/`): `inputs`, `outputs`, `minutes`. A tool takes 2 wood and 1 stone, 60 minutes.
- **`work_hours`** in world.json: 08:00 to 16:00, meal at 12:00.
- **`economy`** in world.json: `stock_targets` (jobs go to what's furthest below its target), `tool_speed` 1.5, `tool_uses` 40, `spoil_per_day` 0.05, `hungry_work_factor` 0.5, `hungry_trust_step` 0.02.

- **Builders** (#199): the morning rule makes at most `economy.max_builder_share` (0.5) of the adults builders, so someone still gathers.
- **Food balance** (measured on #205: 8 villagers eat about 27 food a day): the berry bushes regrow 10 a day and the fishing spot 18, so 28 in all. With 5% spoilage the store should settle near 20, less than a day's meals, so villagers forage at times. A drying rack's 0.2 lifts that to about 100. That makes the rack worth building, and food tight until then. These are calculations, to be checked in the Phase 5 run.

All numbers are placeholders Graeson can tune.
