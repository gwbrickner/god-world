# Room for more life: optimization research

Decision 0048 asked for this before phase 12: "i want there to be a lot of stuff happening but we gotta do hella research on optimization". Three helpers researched it on 2026-12-22, one question each. Lead checked their claims against our code, and dropped one that was wrong (the path finder does not start over at each birth). What's an estimate says so.

## The short answer

- **The model is the limit, not the simulation.** Ten villages of 30 people would take the sim an estimated 50 ms a tick, and a tick has 800 ms even at fast speed.
- **Thinking for several people at once helps a little:** a third more thoughts, at three times the wait for each.
- So more life has to come mostly from **rules, and from choosing well who gets to think,** not from a faster model.

## 1. Thinking faster

**Measured** on the live server with 11 threads, on 11 real thoughts of a small village (about 600 tokens read and 95 written each):

| Thoughts at once | Thoughts a minute | One takes |
| --- | --- | --- |
| 1 (now) | 3.8 | 16 s |
| 2 | 4.3 | 27 s |
| 4 | 5.0 | 47 s |

One run each. Six at once and guessing ahead (n-gram speculation) weren't measured: the test was stopped because of the fan noise.

So for a chat or a command, one at a time stays right, because he's waiting. For the plans people make at night (#391), four at once would give a third more, if we ever need it.

### To test next, in the daytime, smallest first

1. Guessing ahead with n-grams: only a flag, and our JSON answers repeat a lot. Unknown gain.
2. A smaller model (E2B) for easy choices. Google's own numbers have it 2.7 times faster on another device. Needs a check of how good its choices are.
3. One prompt that answers for several people, since much of each prompt is the same. An estimated 2 times more, but people may start to sound alike, and one bad answer loses all of them.
4. Another way of storing the numbers (Q4_0), which some processors read faster.

Not worth it now: other engines (they'd have to support our model, which nobody has confirmed), and a second model that drafts for the first.

## 2. Simulating more people

What grows badly in our code, with the fix. It's issue #389:

| Where | What | Fix |
| --- | --- | --- |
| `routine.gd`, looking for company | everyone looks at everyone, every tick | work out once per tick who wants company, and look only nearby |
| `world.gd`, `entities_of()` | goes through everything on each call | keep a list per kind |
| `save_store.gd` | writes every row again each game hour | write only what changed, if the numbers say so |

After that comes measuring with 30, 100, 300 and 500 people. Threads, other languages or a process per village only if that shows we need them.

**Not allowed to change:** the same seed gives the same world, and saving and loading changes nothing.

## 3. A world that feels bigger than it is

From how other games do it (S.T.A.L.K.E.R., The Sims, Dwarf Fortress, Watch Dogs Legion, Shadow of Mordor). Where a helper found no source for a claim, it isn't here.

1. **Far villages run on the same rules in bigger steps.** Not a second, simpler set of rules: two rule sets drift apart, and then a village looks wrong when you arrive.
2. **Everything that happened is written down with its cause,** and letters, visitors and the chronicle only tell what's written. That's what `happenings` are for (#380). Players forgive surprises, but not ones without a reason.
3. **What he has been told is fixed.** Filling in a far village when he flies there may add detail, and never change what a letter said.
4. **A few people with names, the rest as numbers,** in far villages. Someone gets a name when the story needs them.
5. **The first ten seconds from above** make a village feel alive: smoke, people on their way, lit windows, washing, a field in work. All of it is in the art plan already.

## What this means for phase 12

- Start with **2 or 3 more villages** and not a continent, and see how it feels.
- People in the village he's looking at think as now. In the others only a few named ones do, and only when something big needs a choice.
- The thought budget decides the number, so the tests above come first. None of this is needed for going live with one village.
