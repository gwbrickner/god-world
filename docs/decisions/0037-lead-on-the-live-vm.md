# 0037: Lead gets a shell on the live VM

- **Date:** 2026-12-21
- **Decided by:** Graeson (live session; he offered the access and picked "lead keeps access" over "only while it's empty" and "no shell, you run commands")
- **Replaces:** the rule that agents never get a shell on the live VM (design: Machines; CLAUDE.md: Never)

## Decision

Lead (the `lead` account) gets SSH access to the `godworld-live` VM and keeps it, so it can set up, benchmark, tune and fix the live server. The builder does not: it never gets a shell there.

## Guardrails (lead's)

- **The world is still permanent (core rule 3).** Lead never edits, replaces or deletes live save data or memory by hand. Anything that changes them goes through the backup and restore scripts, and a restore needs Graeson's yes first, except the automatic rollback after a failed nightly update (design: Live).
- **Updates go the normal road.** The live world only ever runs code that merged to `main` and ran clean on staging. Lead doesn't patch files on the live VM. A fix is a PR like any other.
- **Say it before doing it.** Before any action that can stop or slow the live world (a restart, a model swap, a config change, a heavy benchmark), lead posts a line on the current Status issue. Afterwards it posts what it did and what it saw.
- **Read freely, change carefully.** Logs, health checks, `top` and benchmarks while the world is empty need no warning.
- **Nothing private in the repo.** The host's name, address and keys stay out of the repo, issues and PRs (decision 0023). The SSH key lives in lead's home directory only.
- **Graeson can take it back** any time by removing lead's key.
