# LLM benchmark

Times realistic villager thoughts against a running `llama-server`. **Never run in CI** (CLAUDE.md: never call a real model in CI). Results and setup are in `docs/decisions/0001-llm-benchmark.md`.

```sh
~/src/llama.cpp/build/bin/llama-server -m /srv/models/gemma-4-E4B-it-Q4_K_M.gguf \
  -t 7 -tb 7 -c 4096 -np 1 --host 127.0.0.1 --port 8081 &
uv run --frozen python infra/bench/thought_bench.py --url http://127.0.0.1:8081 --runs 5
```

The reply schema in `thought_bench.py` is a benchmark placeholder. The real messages are in `docs/contracts/sim-brain.md`.
