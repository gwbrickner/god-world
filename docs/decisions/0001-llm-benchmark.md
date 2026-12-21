# 0001: LLM benchmark and model choice

- **Date:** 2026-12-21
- **Decided by:** Graeson
- **Asked in:** live session (Phase 0 kickoff, step 6)

## Question

Which small local model the brain starts with, and how many villager thoughts per minute the CPU really gives.

## Setup (all measured by lead on 2026-12-21)

- **Machine:** dev VM `godworld-dev`, Intel Xeon E5-2670 v3 @ 2.30 GHz, 8 vCPU (1 thread per core), AVX2 but no AVX-512, 16 GB RAM. Nothing else heavy was running (load average about 1).
- **llama.cpp:** v1.2.0 (commit 7b923e6), CPU build with `-march=native`, in `~/src/llama.cpp`.
- **Models** in `/srv/models`, both from unsloth, SHA256 checked against Hugging Face:
  - `Qwen3.5-4B-Q4_K_M.gguf` (2.54 GiB, 4.21 B params)
  - `gemma-4-E4B-it-Q4_K_M.gguf` (4.62 GiB, 7.52 B params)
- **Thought test:** `infra/bench/thought_bench.py` against `llama-server` (1 slot, context 4096, prompt cache off).
  - Prompt: the villager-thought prompt in `infra/bench/villager_thought_prompt.txt`, 845 tokens after the chat template (Gemma: 844). It holds a profile, needs, situation, 5 memories, relationships and a 16-action menu.
  - Reply: forced to JSON by a schema with the action as an enum. Qwen thinking off.
  - Runs: 1 warm-up, then 5 timed runs per configuration, temperature 0.7.

## Results

`llama-bench` (pp512 = prompt processing, tg128 = generation, tokens/s, mean ± sd of 3 runs):

| Model | Threads | pp512 | tg128 |
| --- | --- | --- | --- |
| Qwen3.5 4B | 4 | 26.76 ± 0.14 | 7.87 ± 0.02 |
| Qwen3.5 4B | 6 | 38.32 ± 0.31 | 10.33 ± 0.08 |
| Qwen3.5 4B | 8 | 49.82 ± 1.27 | 10.87 ± 0.14 |
| Gemma 4 E4B | 4 | 42.38 ± 1.45 | 6.79 ± 0.04 |
| Gemma 4 E4B | 6 | 63.13 ± 0.12 | 8.37 ± 0.08 |
| Gemma 4 E4B | 8 | 79.30 ± 2.70 | 8.83 ± 0.06 |

8 threads (every vCPU) was fastest for both models.

Villager thought (means of 5 runs):

| Model | Threads | Prompt tokens/s | Generation tokens/s | Tokens out | Seconds per thought (mean / max) | Thoughts per minute | Valid JSON + menu action |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Gemma 4 E4B | 8 | 77.36 | 8.65 | 46.8 | 16.22 / 16.68 | 3.70 | 5/5 |
| Gemma 4 E4B | 6 | 60.10 | 7.81 | 46.8 | 19.92 / 20.52 | 3.01 | 5/5 |
| Qwen3.5 4B | 8 | 50.36 | 11.44 | 42.2 | 20.39 / 20.60 | 2.94 | 5/5 |
| Qwen3.5 4B | 6 | 36.82 | 9.72 | 43.2 | 27.30 / 28.06 | 2.20 | 5/5 |

A longer 1053-token version of the prompt took 26.89 s and 26.22 s (2 runs, Qwen, 8 threads).

## What it means at normal speed

One game day is 120 real minutes, so there are 120 × thoughts/min thoughts per game day:

| Configuration | Thoughts per game day | Per villager, 8 villagers | 20 villagers | 30 villagers |
| --- | --- | --- | --- | --- |
| Gemma, 8 threads | 444 | 55 | 22 | 15 |
| Gemma, 6 threads | 361 | 45 | 18 | 12 |
| Qwen, 8 threads | 353 | 44 | 18 | 12 |
| Qwen, 6 threads | 264 | 33 | 13 | 9 |

The design doc's estimate was 2 to 4 thoughts a minute (240 to 480 a day, or 12 to 24 per villager with 20 villagers). The measured numbers fall inside it.

**Caveats:**

- This is the dev VM. The live VM (10 vCPU) hasn't been measured.
- 8 threads takes every core, so the sim and the brain will compete with it.
- The prompt cache was off (worst case).
- One prompt only.
- Tool calling wasn't tested. Only grammar-forced JSON, which is what the contract uses.

**Quality** (one prompt, 10 replies per model, anecdotal):

- Gemma chose `bake_bread` all 10 times, which was sensible (enough flour, and the god's standing order).
- Qwen varied (pray, research, go to Ana), but chose `grind_grain` in 5 of 10 runs even though the prompt said the grindstone was cracked.

## Decision

**Gemma 4 E4B (Q4_K_M)** is the starting model, at 8 threads on the dev VM. Rerun `infra/bench/thought_bench.py` on `godworld-live` before setting the population cap there.
