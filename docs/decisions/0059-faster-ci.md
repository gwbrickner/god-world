# 0059: Tests run side by side, and not twice for the same commit

- **Date:** 2026-12-22
- **Decided by:** lead

## Why

`ci` took 2 minutes last night and takes 7 to 9 now, because a lot of tests came in. Every PR that needs a review also ran all of it twice: once when it opened, and again when lead took `hold` off, for the same commit.

## Decision

1. **Side by side:** `linux` (lint, all the small suites, the soak), `unit` (the sim's unit tests, in two halves), `export` with `windows` after it. `ci` is still the only required check, and it waits for all of them.
2. **Not twice:** when a label comes or goes and every one of these jobs has passed for exactly this commit, they're skipped. A push, a new PR or an edited description runs everything.
3. **What we give up:** taking `hold` off used to test the PR against the newest `main` once more. Now a PR can go in that was tested against an older one. Main runs everything after each merge, lead's `redwatch` reports a red run, and a red `main` is fixed before anything else.
