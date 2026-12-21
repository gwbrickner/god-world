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
godot --headless --path sim -- --server          # run the world at normal speed until stopped
godot --headless --path sim -- --run-ticks 1440  # run one game day as fast as possible, then exit
godot --headless --path sim -- --smoke-test      # check that the project boots, then exit
```

One tick is one game minute, and normal speed is one tick every 5 real seconds. The world's start time and the season names are placeholders to tune in `content/config/world.json`.

## Workflow

Issues go to PRs, one issue per branch and one PR per issue. PRs auto-merge when the `ci` check is green and there's no `hold` label. See `CLAUDE.md` for the full workflow.
