# 0029: Stop work at 80% of an account's weekly usage

- **Date:** 2026-12-21
- **Decided by:** Graeson ("if at all possible, stop work when weekly usage on either account hits 80%")
- **Asked in:** live session

## Decision

Each agent stops working once its own Claude account has used 80% of its weekly limit, and starts again by itself once the week resets.

## How (lead)

- Claude Code gives the status line `rate_limits.seven_day.used_percentage` (claude.ai plans only, after the session's first reply). `infra/usage-snapshot.sh`, set as each agent's status line with `refreshInterval: 60`, saves it to `~/.godworld-usage.json`.
- `infra/usage-check.sh` reads that file: exit 0 under the limit, 3 at or over it, 4 unknown. A reading at or over the limit counts until its `resets_at`, however old, because a stopped agent can't refresh it.
- **Every check-in starts with `infra/usage-check.sh`.** On exit 3 the agent:
  1. leaves handoff comments on its in-progress issues,
  2. posts a short report on the Status issue saying it stopped at 80% and when the week resets, and sends `infra/notify.sh report`,
  3. deletes its recurring check-in and report crons and stops its monitors,
  4. schedules one cron at the reset time that starts the loops again.
- **The watchdog** (`infra/agent-watchdog.sh`) doesn't start a session while the check says 3.
- **It's 95 since 2026-12-22 (decision 0055).** `GODWORLD_USAGE_LIMIT` changes it. So does a number in `~/.godworld-usage-limit`, for one account (decision 0055).

## Limits

- The figure only updates while a session is running, so an agent can go a little past 80% between check-ins (up to 15 minutes of work).
- Not verified: that this 7-day figure is exactly the "weekly limit" `/usage` shows. The docs describe it as the 7-day window.
