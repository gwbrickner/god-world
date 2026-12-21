# 0031: How building orders, projects and proposals travel

- **Date:** 2026-12-21
- **Decided by:** lead (contracts are lead's), built on decision 0028 point 4

## Decision

- **Build orders:** a `build` order (`content/orders/build.json`) targets a building, with an optional `near` place. In `god_command`, the build entry's targets carry `detail`, the read-back numbers the sim works out from content (builders = `workers`; time = `build_hours` / `workers` in work hours, said as hours or as work days of 8 hours, leaving out the fetching: "about 1 work day"). The brain's summary quotes that `detail` word for word, so the numbers Graeson confirms come from the sim, not the model.
- **Who builds:** the order's scope, up to `workers`, people with the builder job first. After that, builders keep at it during work hours.
- **Projects** go in the snapshot (stage, progress, missing materials, builders). A finished one becomes a place, and the sim sends `world_static` again.
- **Proposals:** a morning plan may carry one `propose` (building, near, reason) when the request offered `proposals`. No extra thought. At most one open per villager and `proposals.max_open` (3) in the village; they close after `expire_days` (3). They're in the snapshot, the client answers with `proposal_answer`, approving makes a project, and the proposer remembers the answer.

- **Job orders (#198):** `content/orders/work_as.json` with target kind `job` sets a villager's job until Graeson says otherwise ("Tom works as a builder from now on"); `any_work`, with no target, gives it back to the morning rule. Both order files come with #198, since the sim needs them first. Snapshots and `villager_detail` carry `job`.

- **Materials** count as used once delivered to the site.
- **New houses:** nobody moves in during Phase 5. Each family already has a house; moving in comes with new families in Phase 7, and `beds` waits for that.

Numbers are placeholders.
