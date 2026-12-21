# 0034: scholars, and thinking that depends on who you are

**Decided by:** Graeson, 2026-12-21, live ("Both"). Lead set the placeholder numbers.

## His words

"will villagers have specialties? i think that could be cool and different types of villagers could think more or less and have different types of requests, like a scientist could think of new things to request yk?"

## Context

Phase 5 has jobs (woodcutter, stonecutter, gatherer, builder, toolmaker, each fitting a trait) and the trait sliders already shape what villagers say. The design's inventions (Phase 8) come from curious villagers. The one real limit is the thought budget: the model makes about 2 to 4 thoughts a minute for the whole village, so a villager who thinks more takes thoughts from the rest.

Options he was shown: 1. a scholar job; 2. thinking by personality; 3. both; 4. keep it as planned.

## Decision: both, in Phase 6 (with the request board)

1. **A scholar job** (the medieval "scientist"). A scholar spends work hours thinking up ideas instead of gathering or building, gets **2 extra thoughts a day** for it (placeholder), and posts ideas to the request board: new things the village could have, with a reason. A scholar's requests aren't limited to buildings in the data files, which is how inventions reach the board before Phase 8. The job fits the curious trait. Jobs are picked by rule each morning or ordered by Graeson, as in decision 0031, so a village of 8 has at most **1 scholar** until it grows (placeholder).
2. **Thinking depends on personality.** How often a villager gets a free thought (the meetings and the extra thoughts beyond the fixed morning plan and evening reflection) scales with traits: curious and driven think more, lazy and set-in-their-ways think less. Placeholder range: **0.5× to 1.5×** the base share. Morning plans and evening reflections stay one each for everyone, so nobody goes blank.
3. **Scholars think deeper, not only more often.** A scholar's thought gets a bigger prompt (more memories and more facts about the village) and room for a longer answer. Placeholder: about **2×** the prompt and answer size of an ordinary thought, so maybe 30 to 40 s instead of about 17 (an estimate, to be measured). Lazy and set-in-their-ways villagers lean on routines and think less (point 2), and that's what pays for it. The total thoughts per minute stays the same, since the model runs one thought at a time; they go where thinking matters. The Phase 6 check reports seconds per thought by job, and how long thoughts wait in the queue.
4. **Different types ask for different things.** A villager's job and traits go into the request offer, so a toolmaker tends to ask for workshop things, a gatherer for food stores, and a scholar for new ideas.

The total stays inside the thought budget: extra thoughts come out of the shared queue, and the Phase 6 check reports thoughts per villager per day.

## Later, the same day

Graeson, live: "i feel like that could decrease processing time because then some villagers don't think as much and it allows others to think harder", then "i like the idea about the harder thinking and the lazy villager stuff". Point 3 records it.

## Open

The numbers (2 extra thoughts, 1 scholar per 8, 0.5× to 1.5×, 2× deeper) are placeholders for Graeson to tune once he sees the board fill up.
