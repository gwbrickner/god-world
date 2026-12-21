# brain

Python 3 service (FastAPI): thought queue, villager memory and prompt building. It talks to llama.cpp's OpenAI-compatible HTTP server. So far it only accepts the sim's connection and checks every message. Its tests live in `tests/brain/`.

Run it from this folder:

```bash
uv run python -m godworld_brain
```

| Option | Environment variable | Default | What it is |
| --- | --- | --- | --- |
| `--host` | `GODWORLD_BRAIN_HOST` | `127.0.0.1` | Address to listen on |
| `--port` | `GODWORLD_BRAIN_PORT` | `8765` | Port to listen on |
| `--llama-url` | `GODWORLD_LLAMA_URL` | `http://127.0.0.1:8080` | llama.cpp's server (not used yet) |

An option beats its environment variable.

- `ws://<host>:<port>/v1/sim`: the sim connects here (`docs/contracts/sim-brain.md`), one at a time. A message that breaks the contract closes the connection with code 1008 and the reason. A second sim is closed with 1013.
- `http://<host>:<port>/v1/health`: `{"ok": true, "sim_connected": false}`

`llm.py` is the only way to the model: `LlamaServer.complete(messages, schema)` returns an object that matches the schema, or a `Failure` with the reason. Tests use `FakeLLM` instead. To ask the real model one question: `uv run python infra/check_llm.py --real` from the repo root.
