# Conventions

Written by `lead` and approved by Graeson on 2026-12-21. Every agent follows this. To change it, open a `question` issue.

## Progress reports

**Where:** a comment on the **Status issue of the phase the work belongs to** (`Status: Phase N`, one per phase, Phases 0 to 10). Work in two phases gets a report on each.

**Short updates are automatic:** `.github/workflows/status.yml` posts one line on the phase's Status issue whenever a PR merges, or an issue in that phase is filed, closed or reopened. That needs the right milestone on the issue or PR. Don't post these by hand.

**Full summaries (when):** at the end of every session, every 2 hours or so during a long session, and right away whenever you get blocked. Lead and builder each post their own.

**Check-ins:** in a long session, lead and builder each check GitHub about every 15 minutes for comments addressed to them (`@lead:` or `lead:` for lead, `builder:` for builder), and answer or act on them. That's how the two agents talk: they can't message each other directly.

**Rules:**

- Blockers and questions go first. Phone-skimmable: short lines, `#N` links, no walls of text.
- Report only what you actually did, ran and saw. Label guesses and estimates as such.
- Every question for Graeson also has its own `question` issue. The report links it and says what it blocks.
- Leave a section in with "none" rather than deleting it.

**Phone push (decision 0011):** both agents post to GitHub as Graeson's account, so GitHub never notifies him. After posting, send a push with `infra/notify.sh`. The push carries a one-line summary and the link only, never the full report.

| When | Command |
| --- | --- |
| After every Status-issue report | `infra/notify.sh report "<who>: <one-line summary>" <comment URL>` |
| A new `question` issue, or `question` added to one | `infra/notify.sh question "<issue title>" <issue URL>` |
| You're blocked and only Graeson can unblock it (a decision, a manual step, money, the live world) | `infra/notify.sh blocked "<one line>" <issue or PR URL>` |

Graeson's phone should only buzz when it's worth it. Review holds, CI fixes and other agent-to-agent business go in the next report, not in their own push.

If the script says "push NOT sent", say so in the report. Don't retry in a loop.

**Format** (copy this):

```markdown
**<lead|builder> · YYYY-MM-DD · <session end | blocked>**

🚧 **Blockers**
- none

❓ **Questions for Graeson**
- #N <one line> (blocks #M)

✅ **Done**
- #N <what>: PR #M merged

🔄 **In progress**
- #N <what's done, what's left>

➡️ **Next**
- #N

🧪 **Tests and numbers**
- `make test`: green (N passed)

```

## Commit messages and PR titles

PRs are squash-merged, so **the PR title becomes the commit on main**.

- **PR title:** `<area>: <imperative summary>`, at most 72 characters and no trailing period. Area is one of `engine`, `brain`, `content`, `panel`, `infra`, `docs`, `ci` (the first five match the issue labels). **No issue number in the title**: GitHub appends `(#PR)` when it squash-merges, and the PR body links the issue. CI checks the title.
- **Commits on a branch:** `<area>: <imperative summary> (#issue)`. The body says why, wrapped at about 72 columns, and ends with any attribution lines.

```text
engine: add fixed tick clock (#12)

One tick is one game minute. Speed only changes ticks per real second,
never what a tick does (core rule 4).
```

That lands on main as `engine: add fixed tick clock (#15)`, where #15 is the PR.

## Pull requests

Use `.github/pull_request_template.md`. CI fails a PR if:

- a section is missing or empty (write "n/a" where it doesn't apply)
- the Issue section doesn't say `Closes #N`. Use `Part of #N` only for a tracking issue that stays open, like the Phase 0 issue.

Sections: what and why, issue, how it was tested, risk, docs updated, decisions it depends on.

**Merging:** `gh pr merge --auto --squash`. The repo's squash setting uses the PR title and body as the commit on main.

**Risk review gate (decision 0012):** when a PR changes `sim/` or `brain/`, or has the label `engine` or `brain`, `ci` adds `hold` and fails, so it can't merge before lead reviews it. The gate is the last step of the required `ci` job, so the Linux and Windows tests still run on a held PR and show whether it's green otherwise.

- Lead reviews and posts a comment. If there's no real problem, lead removes `hold`, which re-runs `ci`, and auto-merge goes ahead.
- If there is a real problem, `hold` stays and the comment says what to fix.
- Builder: don't remove `hold` yourself. Keep working on the next independent `ready` issue while you wait.
- The automatic review hold doesn't send Graeson a push. Only a `hold` for a real problem does.

**Vendored code:** third-party addons in `sim/addons/` (GUT, godot-sqlite) are kept byte-identical to their release and skip the formatters and linters.

## Issues

Markdown templates in `.github/ISSUE_TEMPLATE/`. Agents file issues with `gh issue create --body` and copy the matching template's sections.

**Every issue belongs to a phase:** give it the phase's milestone (`Phase N: <name>`, matching the build phases in docs/design.md) with `--milestone` when you file it. Questions go under the phase they block. Lead checks for issues without a milestone at every check-in and creates the next phase's milestone when its first issue is filed.

| Template | Who files it | Labels |
| --- | --- | --- |
| `feature.md` | lead | one area label, plus `ready` once it has no open questions |
| `bug.md` | anyone | one area label |
| `question.md` | anyone | `question` |
| `villager-request.md` | the panel's "build it" button, or lead by hand | `villager-request` |

A feature issue may only be marked `ready` when its "Open questions" section says "none".

## Formatting and linting

[pre-commit](https://pre-commit.com/) runs the same hooks on every commit (installed by `make setup` or `make hooks`) and in the `ci` job (`make lint`, all files). Every tool is pinned in `uv.lock` and runs through `uv run --frozen`, with no Node and no downloads from pre-commit. Run `make lint` before you push. It fixes what it can, so re-stage and commit the changes.

| Language | Tool (version) | What it does |
| --- | --- | --- |
| GDScript | gdtoolkit 4.8.0: `gdformat`, `gdlint` | format, lint (default rules) |
| Python | ruff 0.17.8: `ruff format`, `ruff check --fix` | format, lint (rules E, F, W, I, B, UP; line length 120) |
| JSON | pre-commit-hooks 6.0.0: `check-json`, `pretty-format-json` | syntax, 2-space indent, key order kept |
| YAML | yamllint 1.38.0 (`.yamllint.yaml`) | lint, `--strict`, line length 120 |
| Markdown | pymarkdownlnt 0.9.43 (`.pymarkdown.json`) | lint only (no line-length rule; one line per paragraph) |
| All text | pre-commit-hooks 6.0.0 | final newline, no trailing whitespace |

Not checked:

- `docs/design.md` skips Markdown lint, because it's an export of the Claude Doc.
- Godot-written files (`.tscn`, `.tres`, `.uid`, `project.godot`) are left as Godot writes them.

**Godot 4.7 caveat:** gdtoolkit has no 4.7 release. 4.8.0 is the newest, and its grammar was not checked line by line against 4.7. It parsed our scripts and a sample of 4.x syntax (typed arrays and dictionaries, lambdas, `match`, `await`, annotations, signals). If gdformat or gdlint rejects valid 4.7 code, open an issue rather than reformatting around it. Godot's own parser (the smoke test) is the final word.

## Editor settings

`.editorconfig` at the repo root: UTF-8, LF line endings, a final newline and trimmed trailing whitespace everywhere.

| Files | Indent |
| --- | --- |
| GDScript (`.gd`, `.gdshader`) | tabs (Godot editor and gdformat default) |
| Python | 4 spaces |
| JSON, YAML, Markdown and everything else | 2 spaces |
| `Makefile` | tabs |
