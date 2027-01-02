#!/usr/bin/env bash
# LINDA benchmark matrix — each model measured alone, at 128K and 256K.
set -uo pipefail
RESULTS=/speed-storage/linda-inference-bench/results.jsonl
: > "${RESULTS}"

for m in qwen4:35b-a3b qwen3.8:27b nemotron-3.5-bolt:74b-a9b; do
  for c in 131072 262144; do
    echo "=== ${m} @ ${c}  $(date -Is) ==="
    if ! bash /speed-storage/linda-inference-bench/bench.sh "${m}" "${c}"; then
      echo "BENCH_FAILED ${m} ${c}"
    fi
    sleep 10
  done
done

echo "MATRIX_DONE $(date -Is)"
