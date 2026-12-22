# content

JSON data files, one folder per type and one object per file: `content/<type>s/<id>.json`. Each file must pass `schemas/<type>.schema.json`, and its `id` must match its filename. Check with `make test-content`.

See `docs/decisions/0004-content-layout.md`. The files here now are design-doc **examples** until each type is designed.

## Phase 1 content

| Folder | What | Notes |
| --- | --- | --- |
| `needs/` | The six needs | `active: false` needs stay at `start` until their systems exist |
| `places/` | Well, food store, 3 family houses, a forest and a quarry (Phase 5) | Positions in meters from the island center |
| `villagers/` | The 8 starting villagers in 3 families | `house` must be a place that provides `sleep` |
| `schedules/` | Daily schedule (`default`) | Minutes from midnight |
| `eras/` | Medieval and Renaissance (decision 0045) | When all of an era's `key_techs` are known, the world moves to `next` |
| `techs/` | The tech tree (phase 8) | `requires` can't loop; a `requires_tech` elsewhere must name a tech here |
| `config/` | `world.json`: island size, walk speed, talk rules, start time, season names, autosave | |

Every number and name here is a **tunable placeholder** (decision 0009). Graeson tunes them by playtesting.

## Requests that were made

`fulfilments/` (from Phase 6) says that a request from the board has been made: `<world id>-<request id>.json`, added by the pull request that adds the content. The ids are on the `request:` line of the request's GitHub issue. When that world starts, the request leaves the board and everyone who asked for it or backed it remembers `line` (decision 0036).
