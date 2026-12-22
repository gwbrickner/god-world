# 0055: Lead's account pauses at 95%

- **Date:** 2026-12-22
- **Decided by:** Graeson ("pause at 95 and then send me a ntfy and i'll reset your usage")

## Decision

The account that lead and the artist share works until 95% of its week instead of 80% (decision 0029). Then lead hands off, pauses, and sends one `blocked` push, and Graeson uses a reset.

- The builder's account stays at 80% until he says otherwise.
- The limit is a number in `~/.godworld-usage-limit` of that account's Linux user, which `infra/usage-check.sh` and the watchdog both read.
- The last 5% are for the handoff, since the artist may be in the middle of something too.
