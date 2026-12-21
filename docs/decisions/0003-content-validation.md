# 0003: Content is validated with Python jsonschema, draft 2020-12

- **Date:** 2026-12-21
- **Decided by:** Graeson
- **Asked in:** live session (Phase 0 kickoff)

## Question

What validates `content/` against `schemas/`, and which JSON Schema draft the schemas use.

## Options

- Validator: **Python `jsonschema` + our own script** / `check-jsonschema` CLI / `ajv-cli` (Node).
- Draft: **2020-12** / draft-07.

## Decision

**Python `jsonschema`** (pinned in `uv.lock`) driven by `tests/content/validate_content.py`, which can grow cross-file checks later. Every schema uses **draft 2020-12** (`"$schema": "https://json-schema.org/draft/2020-12/schema"`).

Phase 0 starts with two **example** schemas, `action` and `building`, copied field-for-field from the design doc's examples. They are placeholders until each content type is designed properly.
