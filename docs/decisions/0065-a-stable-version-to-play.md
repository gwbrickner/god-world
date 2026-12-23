# 0065: A stable version to play

- **Date:** 2026-12-23
- **Decided by:** Graeson. How it works is lead's
- **Asked in:** live session

## His words

"just keep a stable branch for my gameplay", after "u just don't have to push anything, make sure you're still working i didn't tell u not to"

## Decision

- The branch **`stable`** is the version he plays. The staging world runs it, and his launcher downloads its build.
- **`main` never waits for him.** Everybody goes on merging to it, also while he plays.
- **Lead moves `stable` forward** with `infra/set-stable.sh`, to a commit of `main` whose CI has passed and that somebody has tried in the app when it changes what one sees. Never while he plays, unless it mends something that bothers him right now.
- `stable` never goes back. A bad version is mended on `main`.
- The artist and builder try new things on builds of `main`, on worlds of their own.

## Why

Before this, staging followed every merge within minutes, and so did the build his launcher downloads. To keep a quiet version for him, lead had everybody stop merging for an afternoon, which cost work for nothing.
