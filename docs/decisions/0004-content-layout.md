# 0004: Content layout is one folder per type, one object per file

- **Date:** 2026-12-21
- **Decided by:** Graeson
- **Asked in:** live session (Phase 0 kickoff)

## Question

How content files are laid out, and how the checker knows which schema a file uses.

## Options

- **Folder per type**: `content/actions/bake_bread.json`, checked against `schemas/action.schema.json`.
- **Flat with a `type` field** in every file.
- **One file per type**, holding an array.

## Decision

**Folder per type.** `content/<type>s/<id>.json` holds exactly one object, checked against `schemas/<type>.schema.json` (the folder name minus its trailing `s`). The object's `id` must equal the filename. A file outside a type folder, or a folder without a schema, fails the check.
