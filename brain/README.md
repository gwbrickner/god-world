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
| `--timeout` | `GODWORLD_LLM_TIMEOUT` | `60` | Seconds an answer may take that somebody waits for: talks, recaps |
| `--patient-timeout` | `GODWORLD_LLM_PATIENT_TIMEOUT` | `120` | The same for typed commands, and for what nobody waits for: plans, looking back, ideas, news |
| `--memory-db` | `GODWORLD_MEMORY_DB` | `~/.local/share/godworld/memory.sqlite` | The file with the villagers' memories. Back it up together with the world save |
| `--thought-log` | `GODWORLD_THOUGHT_LOG` | `~/.local/share/godworld/thoughts.jsonl` | Where every thought is written down |

An option beats its environment variable.

- `ws://<host>:<port>/v1/sim`: the sim connects here (`docs/contracts/sim-brain.md`), one at a time. A message that breaks the contract closes the connection with code 1008 and the reason. So does being the second sim.
- `http://<host>:<port>/v1/health`: `{"ok": true, "sim_connected": false}`
- `http://<host>:<port>/v1/stats`: how many thoughts are waiting, how many of each trigger kind were dropped since the brain started (`dropped_since_start`), and for the last 1, 10 and 60 real minutes how many were done, dropped and failed, thoughts per minute (only those done), the model's average seconds, and the average prompt tokens it reused from the prompt before (`average_prompt_tokens_reused`) and had to read (`average_prompt_tokens_processed`)

Every thought and god command goes in the thought log, told apart by `kind` (`thought` or `command`; older logs have only thoughts, and no `kind`): the request, the memories and last reflection in the prompt, the prompt, the model's raw text, the answer or failure, and timings. The model never answers twice the same way, so to reproduce a bug, play the log back with `FakeLLM.from_log(path)`, using the same version of the brain: a changed prompt is an error. The log is one JSON object a line, in up to 5 files of 50 MB (placeholders). A command's entry also has its `tick` and the `read_back` that was sent.

Villagers' memories (`memory.py`) come from the sim's `memory_event`s, and each world has its own. When a sim says hello, everything its world remembers from after the hello's tick is deleted, since the world went back to an older save. Memories of low importance are forgotten after some game days. The numbers are placeholders in `MemoryRules`. A morning plan's prompt has the villager's memories and how they get along with the others, and the answer has one to three goals. Goals that aren't on the menu are left out. When the sim offers buildings (`proposals` in the request), the plan can also ask the god for one of them, with a reason. The model has to answer that every time, with `null` for no, because it never fills in a field that it may leave out. Empty answers are dropped before the sim gets them. When requests are already on the board (`proposals.open`), the villager can back one of them instead. The model has one field for both choices, and the brain sends it on as `propose` or `back`. A scholar's idea (`idea` in the request) has a prompt of its own, `idea_prompt.txt`, and an answer with a title and a reason, or `null`. A request with `depth: deep` gets `thinking.deep_factor` times the memories and room for the answer (`content/config/world.json`). In the evening the model gets the villager's last 24 hours and writes a short reflection. It stays in the brain, and later prompts for that villager have the last one. A `mind_request` is answered from the same file at once, without the model: the newest memories, the last reflection, and the `reason` of the villager's latest thought. When two villagers talk, the model gets a few memories of each and answers with a line on what they talked about and how it went. What they have to talk about is picked by rule (`talks.py`, #354), so that one topic doesn't go round the village for days: what they did or saw themselves before what they heard, never something they told that partner before, and each talk gets a topic from today, or some small talk. Villagers talk when they want company, so that need is only in a talk's prompt when it's urgent. The sim sends that line back as the talk's memory.

A `recap` (`recaps.py`, `recap_prompt.txt`) is the brain telling the god what happened while they were away. The sim sends the lines of its chronicle, and the brain adds the newest reflections since then, 8 at most (a placeholder). It's queued like a command, and no villager remembers it.

`--fake-llm` makes the brain answer at random, without a model, for a developer's own world (`make dev`).

The prompts are in `godworld_brain/thought_prompt.txt`, `idea_prompt.txt` and `command_prompt.txt`. How villagers talk to the god is one line for all of them, `to_the_god.txt`: plainly, and never as a prayer. Each starts with everything that never changes, because llama.cpp can skip the beginning a prompt shares with the one before. On the dev model server that only happened once the shared beginning was over about 500 tokens (measured in #132), and `thought_prompt.txt` is still well short of that. Talks and evening thoughts have a shorter one, `short_prompt.txt`: what's the same for everyone comes first, and what the answer should be about comes last, because the model listens most to what it read last (#471).

A command's plan is read back in a line the brain writes from the orders, never the model. The wording for each order is its `readback` in `content/orders/`; an order without any is read back by its label. The brain reads `content/orders/` (wording, and which orders can have an end time), when the sim starts to care about each need, and the world's start time from `content/`. A plan has to be confirmed within 10 real minutes. Powers that the god types (`command_powers.txt`) are picked from the command's `powers` and read back by their `label` in `content/powers/`.

`llm.py` is the only way to the model: `LlamaServer.complete(messages, schema)` returns an object that matches the schema, or a `Failure` with the reason. `ask()` also gives the raw text and timings. Tests use `FakeLLM` instead. To ask the real model one question: `uv run python infra/check_llm.py --real` from the repo root.
