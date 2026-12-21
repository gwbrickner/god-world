"""Time realistic villager-thought requests against a running llama-server.

Not part of `make test` or CI: it needs a real model (CLAUDE.md: never call a
real model in CI). Used for docs/decisions/0001-llm-benchmark.md.

Each request sends the same ~800-token prompt with the prompt cache off, so
every thought pays full prompt processing (a worst case: in the game, a
shared prefix may be cacheable). The reply is forced to JSON with a schema whose
"action" must be one of the menu ids. The schema is a BENCHMARK PLACEHOLDER,
not the sim-brain contract.

Usage: python infra/bench/thought_bench.py --url http://127.0.0.1:8081 --runs 5
Prints one line per run and a JSON summary on the last line.
"""

from __future__ import annotations

import argparse
import json
import re
import statistics
import time
import urllib.request
from pathlib import Path

PROMPT = (Path(__file__).parent / "villager_thought_prompt.txt").read_text(encoding="utf-8")
ACTIONS = re.findall(r"^- ([a-z_]+): ", PROMPT.split("## Action menu", 1)[1], re.M)
SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": ["action", "target", "reason"],
    "properties": {
        "action": {"type": "string", "enum": ACTIONS},
        "target": {"type": "string", "maxLength": 60},
        "reason": {"type": "string", "maxLength": 160},
    },
}


def post(url: str, body: dict) -> dict:
    req = urllib.request.Request(url, json.dumps(body).encode(), {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=600) as resp:
        return json.load(resp)


def one_thought(base: str) -> dict:
    body = {
        "messages": [{"role": "user", "content": PROMPT}],
        "temperature": 0.7,
        "max_tokens": 128,
        "cache_prompt": False,
        "response_format": {"type": "json_schema", "json_schema": {"name": "villager_action", "schema": SCHEMA}},
        "chat_template_kwargs": {"enable_thinking": False},
    }
    start = time.monotonic()
    data = post(f"{base}/v1/chat/completions", body)
    wall = time.monotonic() - start
    text = data["choices"][0]["message"]["content"]
    t = data.get("timings", {})
    parsed = json.loads(text)
    return {
        "wall_s": round(wall, 2),
        "prompt_tokens": t.get("prompt_n"),
        "pp_tps": round(t.get("prompt_per_second", 0), 2),
        "gen_tokens": t.get("predicted_n"),
        "tg_tps": round(t.get("predicted_per_second", 0), 2),
        "valid_action": parsed.get("action") in ACTIONS,
        "reply": text,
    }


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", default="http://127.0.0.1:8081")
    ap.add_argument("--runs", type=int, default=5)
    args = ap.parse_args()

    one_thought(args.url)  # warm-up (model pages into RAM); not counted
    runs = []
    for i in range(args.runs):
        r = one_thought(args.url)
        runs.append(r)
        print(f"run {i + 1}: {json.dumps(r)}", flush=True)
    walls = [r["wall_s"] for r in runs]
    summary = {
        "runs": len(runs),
        "prompt_tokens": runs[0]["prompt_tokens"],
        "pp_tps_mean": round(statistics.mean(r["pp_tps"] for r in runs), 2),
        "tg_tps_mean": round(statistics.mean(r["tg_tps"] for r in runs), 2),
        "gen_tokens_mean": round(statistics.mean(r["gen_tokens"] for r in runs), 1),
        "s_per_thought_mean": round(statistics.mean(walls), 2),
        "s_per_thought_max": max(walls),
        "thoughts_per_min": round(60 / statistics.mean(walls), 2),
        "all_valid": all(r["valid_action"] for r in runs),
    }
    print("SUMMARY " + json.dumps(summary))


if __name__ == "__main__":
    main()
