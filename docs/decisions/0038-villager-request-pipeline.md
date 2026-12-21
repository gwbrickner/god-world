# 0038: Accepted villager requests get designed and built without asking again

- **Date:** 2026-12-21
- **Decided by:** Graeson (live session)
- **For:** Phase 6 and later (design: Villager requests become GitHub issues)

## His words

"maybe a easy way to start a pipeline to make new things when villagers ask for things not yet implemented", then, on lead's options: "i want to have to accept the ideas first, but then yes automatically pick it up and design it".

## Decision

1. **Graeson accepts first.** Nothing gets made unless he taps **build it** on a request and submits the `villager-request` issue it opens (decision 0036). That tap is his yes to the idea.
2. **Then lead picks it up by itself.** At every check-in (about every 15 minutes in a session), lead looks for open `villager-request` issues by `gwbrickner` that have no spec yet.
3. **Lead designs it, without asking him.** Lead writes the spec on the issue: which data files (items, buildings, recipes, jobs, actions), the numbers (placeholders he can tune), any new engine work, and placeholder art. It keeps to the game as it is: the core rules, the current era's feel and the thought budget. The usual rule that game design goes to Graeson doesn't apply to the details of an idea he accepted.
4. **Lead asks only if it can't stay small.** That's when the idea needs a core rule changed, something that costs money, a new phase-sized system, or the live world touched. Then it becomes a `question` issue with a push, as usual.
5. **The builder builds it** like any issue, and the content PR adds the `content/fulfilments/` file, so the askers are told when it merges (#260).

## Also decided (lead, from the same talk)

- `make dev`, `make stop` and `make status`: one command to start a world, the brain and the phone panel together on the dev VM.
- A Windows launcher for Graeson's PC: it downloads the latest Windows build and connects to staging. GitHub only lets a signed-in user download workflow artifacts, so CI also publishes the Windows build as a `latest` pre-release that anyone can download.
