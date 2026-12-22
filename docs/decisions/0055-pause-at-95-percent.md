# 0055: Everyone pauses at 95%

- **Date:** 2026-12-22
- **Decided by:** Graeson ("pause at 95 and then send me a ntfy and i'll reset your usage", then "change all the limits to 95 lowkey and just have them send me notifications or tell you to send me a notification")

## Decision

Both accounts, lead's (which the artist shares) and the builder's, work until 95% of the week instead of 80% (decision 0029). At 95% the agent hands off, pauses, and Graeson gets one `blocked` push that says which account it is. Then he uses a reset.

- The builder sends the push itself with `infra/notify.sh blocked`, or mails lead to send it. The artist mails lead.
- A single account can have another limit: a number in `~/.godworld-usage-limit`.
- The last 5% are for the handoff.
