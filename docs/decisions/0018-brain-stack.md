# 0018: Brain service stack

- **Date:** 2026-12-21
- **Decided by:** lead (decision 0013)
- **Asked in:** Phase 3 planning

## Decision

- **FastAPI** for the service, on **uvicorn** (`uvicorn[standard]`, which brings the `websockets` backend). FastAPI is already named in CLAUDE.md's stack. It serves the sim's WebSocket (`/v1/sim`) and plain HTTP for stats and, later, the panel.
- **httpx2** (async) to call llama.cpp's OpenAI-compatible server. No OpenAI SDK: we use one endpoint, and the fewer layers between us and llama.cpp's own JSON-schema output option, the better. (Amended 2026-12-21: was httpx. Starlette 1.11's test client imports `httpx2` and deprecates `httpx`, so the brain uses one HTTP library, `httpx2`, for both. httpx2 is published by the pydantic organization: github.com/pydantic/httpx2.)
- **jsonschema** (already a dev dependency, decision 0003) validates every message in and out against `schemas/messages/`, so it becomes a runtime dependency of the brain.
- Code in `brain/` as a package (`brain/godworld_brain/`), run by `uv run` from the root project. A separate `pyproject.toml` comes only if the brain ever needs to ship alone.
- Exact versions: whoever adds them pins the current release (checked on PyPI at the time, not from memory) in `pyproject.toml` and `uv.lock`, and says which in the PR.
- Tests use the fake LLM (CLAUDE.md, Testing). Nothing in CI calls a real model.
