# 0011: Phone pushes go through ntfy.sh

- **Date:** 2026-12-21
- **Decided by:** Graeson
- **Asked in:** live session

## Question

Both agents post to GitHub as Graeson's account (gwbrickner), so GitHub doesn't notify him about their reports, questions or PRs. How should agents reach his phone?

## Options

- A bot GitHub account per agent: native notifications, but Graeson has to set up the accounts.
- One shared bot account.
- **A push service alongside GitHub**, with ntfy.sh, self-hosted ntfy or Pushover as the service.

## Decision

**ntfy.sh with a secret topic.** Agents run `infra/notify.sh` after progress reports, for new questions, and when they're blocked or a PR is on `hold`. Merges don't push. A push carries a one-line summary and a GitHub link only, because anyone who learns the topic can read it. The topic is stored in `/srv/godworld/ntfy-topic` (group `godworld`), never in the repo.
