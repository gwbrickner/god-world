# 0035: What goes in Phase 6, and how the panel looks

- **Date:** 2026-12-21
- **Decided by:** Graeson (live session)
- **For:** Phase 6 (request board and phone panel)

## Question

Phase 6 is the request board, plus scholars and thinking by personality (decision 0034). Which of these also go in? And how should the phone and web panel look?

## Decision

**In Phase 6:**

1. **The request board** (design: Being the god). Villagers post what they need or have thought up, with who asked, why and how many agree. Several villagers asking for the same thing show as one request with a count (decision 0026, petitions). Graeson can grant it if the game already has it, deny it, or mark it **build it**, which opens a `villager-request` GitHub issue (design: Villager requests become GitHub issues). Phase 5's building proposals become one kind of request.
2. **Scholars, thinking by personality and deeper thoughts** (decision 0034).
3. **Phone panel basics:** commands, speed controls and the request board on his phone and in a browser, over Tailscale only.
4. **While you were away** (decision 0026): a short recap when he opens the panel, of what happened since he last looked, written from talk summaries and reflections.
5. **A simple 2D map** on the panel: a top-down island with villagers, buildings and spots.

**The look:** cozy game style from the start. Graeson first picked "clean and simple", then corrected it the same day: "i meant to say the cozy feel for UI now". So: warm colors, little icons and a parchment notice-board feel, still with big buttons that work one-handed. Some of it may be redone in the Phase 9 art pass, so it shares colors and icons with the PC client where it can.

## Not in Phase 6

- **Villagers bargain** (the `negotiate` pushback answer, design: Pushback). It waits for a later phase, so `negotiate` stays off the menu (decision 0024).
- The village news and the chronicler are Phase 7 (life cycle).

## Done when (Graeson picked lead's recommendation, "requests you answer")

On staging with the real model, over 3 game days:

- villagers post requests to the board, at least one of them a scholar's invention
- Graeson answers one with yes, one with no and one with **build it**, from his phone
- the villagers who asked remember his answer
- **build it** opens a `villager-request` GitHub issue with who asked, why, the village and the era
- the "while you were away" recap and the 2D map work on the panel

Lead runs the check and posts the result on the Phase 6 Status issue. The three answers need Graeson, so lead sends him a push when the requests are up.
