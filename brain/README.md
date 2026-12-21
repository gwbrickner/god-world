# brain

Python 3 service (FastAPI): thought queue, villager memory and prompt building. It talks to llama.cpp's OpenAI-compatible HTTP server. So far it answers `thought_request`s and turns typed commands into plans, one at a time and the most important first. Its tests live in `tests/brain/`.

Run it from this folder:

```bash
uv run python -m godworld_brain
```

| Option | Environment variable | Default | What it is |
| --- | --- | --- | --- |
| `--host` | `GODWORLD_BRAIN_HOST` | `127.0.0.1` | Address to listen on |
| `--port` | `GODWORLD_BRAIN_PORT` | `8765` | Port to listen on |
| `--llama-url` | `GODWORLD_LLAMA_URL` | `http://127.0.0.1:8080` | llama.cpp's server |
| `--queue-limit` | `GODWORLD_QUEUE_LIMIT` | `20` | Thoughts that can wait before the least important are dropped |
| `--memory-db` | `GODWORLD_MEMORY_DB` | `~/.local/share/godworld/memory.sqlite` | The file with the villagers' memories. Back it up together with the world save |

An option beats its environment variable.

- `ws://<host>:<port>/v1/sim`: the sim connects here (`docs/contracts/sim-brain.md`), one at a time. A message that breaks the contract closes the connection with code 1008 and the reason. So does being the second sim.
- `http://<host>:<port>/v1/health`: `{"ok": true, "sim_connected": false}`
- `http://<host>:<port>/v1/stats`: how many thoughts are waiting, and for the last 1, 10 and 60 real minutes how many were done, dropped and failed, thoughts per minute (only those done), and the model's average seconds

Villagers' memories (`memory.py`) come from the sim's `memory_event`s, and each world has its own. When a sim says hello, everything its world remembers from after the hello's tick is deleted, since the world went back to an older save. Memories of low importance are forgotten after some game days. The numbers are placeholders in `MemoryRules`.

The prompts are in `godworld_brain/thought_prompt.txt` and `command_prompt.txt`.

A command's plan is read back in a line the brain writes from the orders, never the model. The wording for each order is in `PHRASES` in `interpreter.py`; an order without any is read back by its label. The brain reads `content/orders/` (labels, and which orders can have an end time) and the world's start time from `content/`. A plan has to be confirmed within 10 real minutes.

`llm.py` is the only way to the model: `LlamaServer.complete(messages, schema)` returns an object that matches the schema, or a `Failure` with the reason. Tests use `FakeLLM` instead. To ask the real model one question: `uv run python infra/check_llm.py --real` from the repo root.
