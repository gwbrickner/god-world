# 0009: Phase 1 (Foundations) scope

- **Date:** 2026-12-21
- **Decided by:** Graeson
- **Asked in:** live session (Phase 0 kickoff, step 8)

## Question

What Phase 1 builds, beyond the design doc's "flat island, capsule villagers walking around with needs, PC client connects to a headless server, villagers keep living after you close the client".

## Decision

| Topic | Decision | Other options offered |
| --- | --- | --- |
| Client link | WebSocket + JSON world snapshots. A sim-client contract (lead drafts, Graeson approves). | Godot high-level multiplayer (ENet) |
| Save storage | SQLite via the godot-sqlite GDExtension (2shady4u, v4.9, targets Godot 4.7.1), vendored in `sim/addons/`. Proven to load on 4.7.2 in CI first. | JSON now, SQLite later; the brain writes SQLite |
| Save format v1 | `meta(key, value)` (save_version, world_id, tick) and `entities(id, kind, data JSON)`. One transaction per save. The file lives in `user://saves/` unless `--save-dir` overrides it. Never in the repo. | Typed tables per entity |
| Autosave | Every game hour (5 real minutes at normal speed), plus on a clean shutdown. The interval is a data setting. | Every 3 or 6 game hours |
| Server host | Staging world on `godworld-dev`, as a systemd user service run by agents. `godworld-live` waits for the nightly pipeline. | Graeson deploys to live by hand |
| Client OS | Windows x86_64 export | Arch Linux; both |
| Island | Small, round and flat, with minimal places: a well, a food store (endless food until phase 5) and one house per family | Plus job spots; a bare island |
| Needs | All six exist as content and show in the client. Hunger (eat at the food store), rest (sleep at home) and social (talk when two villagers meet) change and can be met. Warmth, safety and purpose stay fixed until their systems exist. | Only hunger and rest; all six each with a placeholder fix |
| Day and night | The routine sends villagers home to sleep at night. Sleep hours are content. No visual night until phase 9. | Need-driven only |
| Population | 8 villagers in 3 families (the locked decision). Placeholder names and households are content. The design doc's "10 to 25" line was corrected. | 5 in 2 households |
| Client features | Watch-only: free camera, and click a villager to see name, needs and activity. Commands come in phase 3. | Free camera only; a fixed overview |
| Gameplay numbers | **Delegated:** builder picks placeholders (island size, walk speed, need rates, sleep hours, chat rules), all in content files and marked tunable. Graeson tunes them by playtesting. | Lead proposes and Graeson approves; Graeson gives them |
| New content schemas | **Delegated to lead:** need, place, villager, schedule, written from the design doc's fields, as placeholders Graeson can review on request | Lead drafts and Graeson approves |
