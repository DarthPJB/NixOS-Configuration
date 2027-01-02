# LINDA Inference Bench Harness (2026-12-13)

Archived harness used for the LINDA on-demand inference study
(`documentation/linda-inference-on-demand.md`). It measures Ollama model load,
prefill, decode, RSS/cgroup-tree peak, and basic memory pressure signals on a
live host.

## Files

- `bench.sh` — one model × one context measurement. Emits one JSON object to
  stdout and appends it to `results.jsonl`.
- `run-matrix.sh` — runs the 3-model × 2-context matrix (`qwen4:35b-a3b`,
  `qwen3.8:27b`, `nemotron-3.5-bolt:74b-a9b` @ 131072/262144).
- `smoke-4096-results.jsonl` — validated 4096-ctx smoke results for all four
  candidate models (ornith-1.5:9b, qwen3.8:27b, nemotron-3.5-bolt:74b-a9b,
  qwen4:35b-a3b) captured on 2026-12-13.

## What it measures

Per run:
- model load wall time (`load_duration` from Ollama + wall clock)
- decode throughput (`eval_count/eval_duration`)
- short-prompt prompt-eval throughput
- long-prompt prefill throughput and wall time (synthetic prompt sized to the
  requested context name; see below)
- resident model size/context from `GET /api/ps`
- sampled peak RSS of the bench daemon process tree (serve + runner children)
- ARC size, swap used, MemAvailable before the run
- unload/release wall time

## Usage

Run against a **non-production** Ollama daemon. Do not point this at the live
fleet daemon.

```sh
# 1) serve a bench daemon on an isolated store (example)
env OLLAMA_HOST=127.0.0.1:11436 \
    OLLAMA_MODELS=/speed-storage/linda-inference-bench/models \
    HOME=/speed-storage/linda-inference-bench/ollama-home \
    OLLAMA_MAX_LOADED_MODELS=3 OLLAMA_NUM_PARALLEL=1 OLLAMA_KEEP_ALIVE=30m \
    /nix/store/<ollama>/bin/ollama serve

# 2) create prompt files named by context size
yes "The quick brown fox ..." | head -c 16384   > prompt-4096.txt
yes "The quick brown fox ..." | head -c 524288  > prompt-131072.txt
yes "The quick brown fox ..." | head -c 1048576 > prompt-262144.txt

# 3) run
./bench.sh qwen4:35b-a3b 4096
```

## Constraints / lessons

- Send large prompts with `curl --data-binary @file` (not argv) or you hit
  `ARG_MAX`.
- Do not use `/tmp` for model stores or payloads on this host; `/tmp` is
  `speed-storage/tmp` and was explicitly disallowed for this work.
- `bench.sh` measures the process-tree RSS of the process listening on the
  configured `HOST` port; it is a proxy, not exact allocator accounting.
- `ollama ps` "size" and RSS peak are different quantities; record both.
- A 128K CPU prefill can take ~30 minutes on this hardware; 256K longer.
  Report progress by completed JSON objects, not by wall-clock silence.
- The production store `/speed-storage/ollama` is `ollama:ollama 0700`; an
  unprivileged bench run needs its own store or privileged execution.
- `qwen4:35b-a3b` requires ollama >= 0.40.21 (version gate observed on 0.40.16).
