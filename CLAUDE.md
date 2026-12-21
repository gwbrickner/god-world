# god-world

A persistent 3D god game. Little AI villagers live in a Godot world that runs 24/7 on a Proxmox server, a local LLM decides what they think and do, and Graeson is their god: he gives commands, grants requests and watches them grow from a medieval village into later eras over generations.

**Read `docs/design.md` before starting any work.** It is the full design (vision, locked decisions, systems, feature catalog, build plan). If this file and the design disagree, the design wins; if the design and your issue disagree, ask on the issue.

## Rule zero: ask, don't guess

**Graeson makes every design decision. You implement them.** This rule beats every other rule in this file, including speed.

**What counts as a design decision.** It's anything that changes how the game plays, looks or feels, or how its systems fit together. That includes:

- gameplay rules and numbers
- what villagers can do or know
- the sim-brain contract, data schemas and the save format
- new dependencies, services or tools
- folder structure beyond what the design doc lists
- which model to use
- anything the design doc doesn't already settle

When in doubt, it's a design decision.

**What isn't a design decision.** How you write code to meet an issue's acceptance criteria, once the design doc and the issue already settle the behavior: names, internal structure, how the tests are laid out.

**How to ask:**

- In a live session, stop and ask Graeson directly. Give 2 to 4 options, what each one costs, and which one you'd pick.
- Outside a live session, comment on the issue with the same options, add the `question` label and switch to a different `ready` issue. Don't merge anything that depends on the answer.
- Write every answer down in `docs/decisions/` (one short file per decision) so nobody asks twice.
- Issues written by `lead` may only contain behavior that's already decided. Anything open becomes a `question` issue first.

## Don't make things up

- If you don't know something (an API, how Godot or llama.cpp behaves, a version number, a figure), check the docs or the source, or test it. If you still can't confirm it, say "I don't know" and ask.
- Never invent benchmark numbers, test results, file contents, command output or API signatures. Only report what you actually ran and saw.
- Label anything that's a guess, an estimate or untested.
- If you're blocked or a test fails and you can't fix it, say so plainly. Never weaken, skip or delete a test to get CI green.

## Who's who

| Who | Linux user | Role |
| --- | --- | --- |
| Claude account A | `lead` | Plans phases into issues, owns `docs/contracts/` and `schemas/`, owns CI, writes risk reviews on `engine` and `brain` PRs, keeps docs current |
| Claude account B | `builder` | Takes `ready` issues, implements them on a branch, writes tests, opens PRs that auto-merge when CI is green |
| Gemini (later) | via GitHub | Jules side tasks labeled `jules`, PR reviews, concept art, villager content |
| Graeson | owner | Design calls, playtesting, bug reports. Reach him with an issue labeled `question` |

Until Gemini is set up, `builder` also writes villager content and `lead` does all risk reviews.

## Stack

- `sim/` — Godot 4.7.x, GDScript. One project builds both the headless server and the PC client.
- `brain/` — Python 3 service (FastAPI). Thought queue, villager memory, prompt building. Talks to llama.cpp's OpenAI-compatible HTTP server.
- `panel/` — phone and web panel (stack chosen by lead when phase 6 starts).
- `content/` — JSON data files (items, buildings, actions, techs, eras, needs, traits, events). Every file must validate against `schemas/`.
- Storage — SQLite for world state and villager memory.
- `tests/` — sim soak tests, brain tests, content checks. `make test` runs everything.
- `infra/` — VM setup notes, systemd units, deploy and backup scripts.

## Core design rules (do not break these)

1. **The AI chooses, the game executes.** The LLM only ever returns JSON picking an action from the menu generated from `content/`. The sim validates it; anything invalid falls back to the villager's routine. The LLM never mutates world state directly.
2. **Content is data.** If the engine already supports something, add it as a data file, not code.
3. **The world is permanent.** No gameplay rewind. Backups exist only for crash and bug recovery.
4. **Time is a fixed tick** (1 tick = 1 game minute). Speed changes how fast ticks run, never what a tick does.
5. **The thought budget is real.** Assume a CPU-only LLM doing a few thoughts per real minute. Never design a feature that needs an LLM call per villager per tick.

## Workflow

1. `lead` creates issues with acceptance criteria, one label from `engine`, `brain`, `content`, `panel`, `infra`, and marks them `ready` in priority order.
2. `builder` takes the oldest `ready` issue: comment "taking this", swap `ready` for `in-progress`.
3. Branch name: `<issue-number>-<short-slug>`. One issue per branch per PR.
4. Commit messages say what changed and reference the issue (`#12`).
5. Open the PR with `Closes #N`, then turn on auto-merge: `gh pr merge --auto --squash`.
6. CI red: fix it on the same branch. Don't open a second PR.
7. `engine` and `brain` PRs get a risk review from `lead`. A real problem gets the `hold` label, which blocks the merge until it's fixed and the label is removed.
8. Stopping mid-task (usage limit, end of session): leave a handoff comment on the issue saying what's done, what's left and anything tricky, so the other account can pick it up.

## Conventions and progress reports

`docs/conventions.md` (written by `lead` and approved by Graeson) is the source for code formatting, linting, commit messages, the PR and issue templates, and the progress report format. Until it exists, ask before picking any of these.

- Run the formatters and linters before every commit. The pre-commit hooks and the `ci` job run the same checks.
- Fill in every section of the PR template. Write "n/a" where one doesn't apply instead of deleting it.
- **Report progress at the end of every session**, and whenever you get blocked, in the format and place `docs/conventions.md` sets. Put blockers and questions for Graeson first. Report only what you actually did and saw.

## Every PR must

- Add or update tests. A feature without a test isn't done.
- Keep `make test` green locally before pushing.
- Update `docs/` in the same PR if behavior changes.
- Stay small: one issue per PR. Split big work into several issues. There's no line limit (decision 0006).
- Ship a save migration plus an old-save load test if it changes the save format.

## Testing

- CI uses a **fake LLM**: scripted, deterministic responses. Never call a real model in CI.
- The sim soak test fast-forwards the world headless (`godot --headless`) and checks invariants after every game hour, including:
  - no villager outside the map or inside a solid object
  - no negative resource counts
  - time never goes backward
  - saving then loading produces an identical world
  - every villager action came from the generated action menu
- The real model is tested only on the staging world.

## Never

- Push to `main` directly or bypass CI.
- Touch the `godworld-live` VM or live save data.
- Edit `docs/contracts/` or `schemas/` unless you are `lead`. Builders open an issue instead.
- Commit secrets, tokens, model weights, save files or build output. Models live in `/srv/models` (shared, outside the repo).
- Fix unrelated things in a PR. File a new issue.
- Make a design decision yourself or fill a gap with a guess. See rule zero.

## Environment

- Dev VM `godworld-dev` (VM 300), Ubuntu Server 24.04 LTS, no sudo for agents.
- Godot: `~/.local/bin/godot` (each user installs their own copy, same version as CI).
- llama.cpp: built under `~/src/llama.cpp`; dev model server on `localhost:8080` (one shared instance run by `lead`).
- Models: `/srv/models`, group `godworld`, writable by both agents.
