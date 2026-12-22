# 0040: Phase 7 brief: whole lives, with courting before marriage

- **Date:** 2026-12-21
- **Decided by:** Graeson (live session), from lead's brief. Lead decided the parts at the end.
- **For:** Phase 7, Life cycle. Builds on decision 0039.

## His words

On lead's brief: "yes i like all this, maybe add tiers to relationships like stardew valley where it's like a dating almost stage and then proposal and then marriage if not too too complicated".

## Goal

Villagers live whole lives: they grow up, pair up, have children, grow old and die, and the village remembers them. Every number below is a placeholder Graeson can tune.

## In

1. **Relationship tiers.** A pair goes from the relationship score alone to stages that both of them agreed to:
   - **Acquaintance, friend, close friend:** from the score, as now. Nobody agrees to anything.
   - **Courting:** two unrelated adults who are close friends. One asks in a morning thought, and the other's thought says yes or no. Courting pairs seek each other out, eat together and talk more. It ends if the score falls below friend, or if either one ends it.
   - **Engaged:** after at least 3 game days of courting, one proposes in a thought and the other's thought answers. A wedding is set for 2 game days later.
   - **Married:** a wedding at the well (the village's meeting spot) that everyone comes to. It goes in the chronicle and is remembered.
   - The god can forbid a match with a command, and can't force one.
   - Nobody courts someone who is married or engaged, and widowed villagers can court again.
2. **Households.** A married couple lives in a house with free beds. If there's none, they stay where they are and ask for a house (a request on the board). Children live with their parents.
3. **Births.** A married couple with a free bed in their house and enough food in the stores can have a child, born about 3 game days after it starts showing. One at a time per couple. No births once there are 30 villagers. A child takes the family name of the house they're born in.
4. **Growing up:**
   - **0 to 5:** at home, no thoughts, looked after by whoever is home.
   - **6 to 15:** a few thoughts a day, and they follow a parent around.
   - **From 12:** they help at half speed.
   - **At 16:** they're adults and get a job.
   - They inherit a mix of their parents' traits. Skills are left to a later phase.
5. **Old age.** Elders from 60 walk more slowly. From 70, each birthday has a growing chance of death, and they're ill for a game day first, which shows on the panel.
6. **Death** (decision 0039). Old age, or hunger that has gone on for days, which makes them sick first and puts up a request.
7. **After a death:**
   - A funeral the next morning that everyone comes to.
   - A grave on the map.
   - Family and close friends are sad for a few game days.
   - The family keeps the house. Children with no parent left go to the nearest relative, or else to whoever has the most room.
8. **If everyone dies,** the world stays as it is, empty, and the panel says so. A new world is a separate start, never a rewind.
9. **The chronicle:**
   - One news line a day, written by the brain (one thought a day).
   - A permanent history of notable lives: births, weddings, deaths, and firsts.
   - Both are on the panel, with a family tree.
10. **Also in this phase:** personality drift (decision 0026), households, and phone alerts for births and deaths.

## Out

Life goals, illness and injuries, leaders, a stats dashboard, skills. War and environmental dangers come later (decision 0039).

## Done when

1. **On a fast test world without the model:** a courtship, an engagement, a wedding, a birth, a child growing up and getting a job, and an elder dying of old age with a funeral and a grave. All of it shows in the news and the history.
2. **Then on staging with the real model:** 3 game days without errors, and the thought queue never drops a command or a plan.

## Decided by lead

- **Thoughts:** children 6 to 15 get only a morning plan, every other day. The 0 to 5s get none. Courting, proposals and the answers to them ride on morning plans and talks, so they cost no extra thoughts. The daily news is one thought, queued like `evening_reflection`. Below 30 villagers the budget holds. The real run will check that.
- **Names:** the brain names a newborn in the parents' next morning plan, from a list of medieval first names in `content/`. A name already given to someone alive is skipped.
- **The dead** stay in the save as `dead`, for the family tree and the graves. Their orders, jobs, goals and requests end. What they carried goes into the nearest store. The brain keeps their memories, and others' memories still name them.
- **Save format:** birth season, parents, partner and relationship stage, and death. A migration gives the first eight their families from decision 0039, and birth seasons from their ages.
- **Houses:** `beds` starts to count.
- **The chronicle** keeps its 200 recent lines (#274) and adds a separate, permanent list of notable events.
