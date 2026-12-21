# 0036: How the panel is built, and how the request board works

- **Date:** 2026-12-21
- **Decided by:** lead (the technical side of decision 0035; Graeson decided the scope, the look and the done-when)
- **For:** Phase 6

## The panel

- **What it is:** `panel/` holds static HTML, CSS and plain JavaScript modules. There's no framework, no build step and no npm dependencies, so it's quick to load on a phone and nothing goes stale.
- **How it talks to the world:** it connects straight to the sim's client WebSocket (the PC client's port, sim-client contract v1) and says `hello` as kind `panel`. Phone and PC see the same world through the same messages.
- **Serving it:** a small Python server from the standard library (`infra/panel-server.py`) serves `panel/` as the systemd user unit `godworld-panel`, on staging first. The VMs are reached over Tailscale only (design: Machines), so the panel is too. No login of its own.
- **Tests:** logic lives in modules that `node --test` runs (built into Node 18 and later, already on the dev VM and on GitHub's runners). Every message the panel sends is checked against `schemas/` in the contract tests. `make test` gets a `test-panel` target.
- **The cozy look (0035):** a parchment and notice-board feel from a small set of CSS colour variables, and icons drawn as SVG in the repo. No web fonts or files from other sites, so it works on the tailnet alone. Only our own art or CC0.
- **Phone first:** one column, big buttons, readable at arm's length. It also works in a desktop browser.

## The request board

- **Kinds of request:** `building` (Phase 5's proposals, now on the board) and `idea` (a scholar's invention: a short title and a reason, not tied to anything in the data files). The bargaining kind waits (0035).
- **Who asks:** the morning-plan offer from decision 0033 now also lists the open requests. A villager may ask for something new, or back one that's already up. Backing costs no extra thought. A request shows who asked, why, and how many back it (petitions, 0026).
- **Scholars' ideas** come from their extra thoughts (0034), not from the morning plan.
- **Answers:** **yes** (only if the game has it: a building becomes a project, as in Phase 5), **no**, and **build it** (for anything the game doesn't have yet). Build it marks the request "being made" on the board. The panel then opens a prefilled GitHub new-issue page on Graeson's phone with the label `villager-request`, who asked, why, the village and the era, and he taps Submit. No GitHub token sits on any server.
- **Memories:** everyone who asked or backed it remembers the answer, as Phase 5's proposals do ("The god said yes to the storehouse", "The god will make the windmill").
- **Closing:** unanswered building requests close after `expire_days` (0031). Ideas stay up until they're answered. A build-it request stays as "being made" until the content for it merges. Then lead closes it, and the askers get told.
- **Limits:** `max_open` (0033) counts the `open` requests of all kinds together. Being-made ones don't count, so ideas waiting for a new feature never fill the board.
- **An offer just to back:** a villager also gets the morning offer when there's an open request they haven't asked for or backed, even if `village_needs` is empty. Then `buildings` may be empty, and backing is the only choice besides neither. This adds to decision 0033's turns.
- **Village and era in `issue_text`:** "the first village" and "medieval" as constants in the sim until villages get names and eras exist (Phase 8).

## While you were away

When the panel connects, it sends the tick it last saw. If more than 6 game hours have passed (a placeholder; changed from one game hour on 2026-12-21, see below), the sim asks the brain for a `recap` thought from the talk summaries and reflections since then, and sends back a few sentences. It's one thought per opening, and the queue treats it like a command, so it comes first.

One game hour was too short: at normal speed it's 5 real minutes, and a phone drops its connection whenever the screen locks, so every unlock would have cost a thought at a command's priority. With 6 game hours it's about 30 real minutes at normal speed. Only one recap waits at a time in a world: a client that comes back while one is being written doesn't start a second one.

## The 2D map

Drawn in the panel from `world_static` (the island, places with their size) and the snapshot (where villagers are). There are no new messages, and it's SVG so it scales on any phone.

## Not decided here

The exact message fields. Lead adds them to `docs/contracts/` and `schemas/` before the builder's issues that need them are marked `ready`.
