#!/usr/bin/env bash
# LINDA inference benchmark — one model, one context, one clean measurement.
# Usage: bench.sh <model> <ctx>
# Emits a single JSON object on stdout and appends it to results.jsonl.
set -uo pipefail

M="${1:?model required}"
CTX="${2:?context required}"
HOST="http://127.0.0.1:11436"
OUT=/speed-storage/linda-inference-bench/results.jsonl
PROMPT="/speed-storage/linda-inference-bench/prompt-${CTX}.txt"
TAG="$(echo "${M}-${CTX}" | tr ':/' '--')"
MEMMON="/speed-storage/linda-inference-bench/mem-${TAG}.log"

bench_pid() { ss -ltnpH 'sport = :11436' 2>/dev/null | sed -n 's/.*pid=\([0-9]*\).*/\1/p' | head -1; }
mem_now() {
  local pid rss total
  pid=$(bench_pid)
  [ -n "$pid" ] || { echo 0; return; }
  total=0
  for p in $pid $(pgrep -P "$pid" 2>/dev/null); do
    rss=$(awk '/^VmRSS:/{print $2}' /proc/$p/status 2>/dev/null)
    total=$(( total + ${rss:-0} * 1024 ))
  done
  # also catch runner children of children (one level deeper)
  for c in $(pgrep -P "$pid" 2>/dev/null); do
    for g in $(pgrep -P "$c" 2>/dev/null); do
      rss=$(awk '/^VmRSS:/{print $2}' /proc/$g/status 2>/dev/null)
      total=$(( total + ${rss:-0} * 1024 ))
    done
  done
  echo $total
}
ps_count() { curl -s "${HOST}/api/ps" | jq '.models | length'; }
arc_size() { awk '/^size /{print $3}' /proc/spl/kstat/zfs/arcstats; }
swap_used_kb() { awk '/^SwapTotal|^SwapFree/{print $2}' /proc/meminfo | paste -sd- | awk -F- '{print $1-$2}'; }

unload() {
  local model="$1" i
  curl -s "${HOST}/api/generate" -d "{\"model\":\"${model}\",\"keep_alive\":0}" >/dev/null
  for i in $(seq 1 120); do
    [ "$(ps_count)" = "0" ] && return 0
    sleep 1
  done
  return 1
}

# ---- pre-flight -----------------------------------------------------------
[ -f "${PROMPT}" ] || { echo "missing prompt ${PROMPT}" >&2; exit 1; }
unload "${M}" || { echo "could not unload ${M}" >&2; exit 1; }
sleep 2

MEM_BEFORE=$(mem_now)
ARC_BEFORE=$(arc_size)
SWAP_BEFORE=$(swap_used_kb)
AVAIL_BEFORE=$(awk '/^MemAvailable/{print $2}' /proc/meminfo)

# ---- sampler --------------------------------------------------------------
( while :; do echo "$(date +%s) $(mem_now)"; sleep 2; done ) > "${MEMMON}" &
SAMPLER=$!
trap 'kill ${SAMPLER} 2>/dev/null' EXIT

# ---- 1. load + decode -----------------------------------------------------
WALL_START=$(date +%s%N)
DECODE=$(curl -s -X POST "${HOST}/api/generate" --data-binary "$(jq -n \
  --arg m "${M}" --argjson c "${CTX}" \
  '{model:$m,prompt:"Summarise, in one paragraph, why long-context inference is expensive on a CPU.",stream:false,keep_alive:"30m",options:{num_ctx:$c,num_predict:200,temperature:0}}')")
WALL_END=$(date +%s%N)
DECODE_WALL_MS=$(( (WALL_END - WALL_START) / 1000000 ))

# ---- 2. long-prompt prefill ----------------------------------------------
PF_PAYLOAD=$(mktemp /speed-storage/linda-inference-bench/pf.XXXXXX)
jq -n --rawfile p "${PROMPT}" --arg m "${M}" --argjson c "${CTX}" \
  '{model:$m,prompt:$p,stream:false,keep_alive:"30m",options:{num_ctx:$c,num_predict:1,temperature:0}}' > "${PF_PAYLOAD}"
PF_START=$(date +%s%N)
PREFILL=$(curl -s -X POST "${HOST}/api/generate" --data-binary @"${PF_PAYLOAD}")
PF_END=$(date +%s%N)
rm -f "${PF_PAYLOAD}"
PREFILL_WALL_MS=$(( (PF_END - PF_START) / 1000000 ))

# ---- 3. resident size + peak ---------------------------------------------
PS_JSON=$(curl -s "${HOST}/api/ps")
PS_SIZE=$(echo "${PS_JSON}" | jq -r --arg m "${M}" '.models[] | select(.name==$m or (.name|startswith($m))) | .size' 2>/dev/null | head -1)
PS_CTX=$(echo "${PS_JSON}" | jq -r --arg m "${M}" '.models[] | select(.name==$m or (.name|startswith($m))) | .context_length' 2>/dev/null | head -1)

kill "${SAMPLER}" 2>/dev/null; wait "${SAMPLER}" 2>/dev/null
MEM_PEAK=$(awk 'NR==1{m=$2+0} {if($2+0>m)m=$2+0} END{print m+0}' "${MEMMON}" 2>/dev/null || echo 0)
MEM_AFTER=$(mem_now)

# ---- 4. release -----------------------------------------------------------
REL_START=$(date +%s%N)
unload "${M}"
REL_END=$(date +%s%N)
RELEASE_MS=$(( (REL_END - REL_START) / 1000000 ))

# ---- emit -----------------------------------------------------------------
jq -n \
  --arg model "${M}" --argjson ctx "${CTX}" --arg ts "$(date -Is)" \
  --argjson load_ns "$(echo "${DECODE}" | jq '.load_duration // 0')" \
  --argjson decode_n "$(echo "${DECODE}" | jq '.eval_count // 0')" \
  --argjson decode_ns "$(echo "${DECODE}" | jq '.eval_duration // 0')" \
  --argjson prompt_n "$(echo "${DECODE}" | jq '.prompt_eval_count // 0')" \
  --argjson prompt_ns "$(echo "${DECODE}" | jq '.prompt_eval_duration // 0')" \
  --argjson decode_wall_ms "${DECODE_WALL_MS}" \
  --argjson pf_n "$(echo "${PREFILL}" | jq '.prompt_eval_count // 0')" \
  --argjson pf_ns "$(echo "${PREFILL}" | jq '.prompt_eval_duration // 0')" \
  --argjson pf_ev_n "$(echo "${PREFILL}" | jq '.eval_count // 0')" \
  --argjson pf_ev_ns "$(echo "${PREFILL}" | jq '.eval_duration // 0')" \
  --argjson pf_wall_ms "${PREFILL_WALL_MS}" \
  --arg ps_size "${PS_SIZE:-unknown}" --arg ps_ctx "${PS_CTX:-unknown}" \
  --argjson mem_before "${MEM_BEFORE:-0}" --argjson mem_peak "${MEM_PEAK:-0}" \
  --argjson mem_after "${MEM_AFTER:-0}" \
  --argjson arc_before "${ARC_BEFORE:-0}" \
  --argjson swap_before_kb "${SWAP_BEFORE:-0}" \
  --argjson avail_before_kb "${AVAIL_BEFORE:-0}" \
  --argjson release_ms "${RELEASE_MS}" \
  '{
    ts: $ts, model: $model, ctx: $ctx,
    load_seconds: ($load_ns/1e9),
    decode: { tokens: $decode_n, seconds: ($decode_ns/1e9),
              tok_per_s: (if $decode_ns>0 then ($decode_n*1e9/$decode_ns) else null end),
              wall_ms: $decode_wall_ms },
    short_prompt: { tokens: $prompt_n, seconds: ($prompt_ns/1e9),
                    tok_per_s: (if $prompt_ns>0 then ($prompt_n*1e9/$prompt_ns) else null end) },
    prefill: { tokens: $pf_n, seconds: ($pf_ns/1e9),
               tok_per_s: (if $pf_ns>0 then ($pf_n*1e9/$pf_ns) else null end),
               wall_ms: $pf_wall_ms, gen_tokens: $pf_ev_n },
    resident: { size: $ps_size, context_length: $ps_ctx,
                cgroup_before: $mem_before, cgroup_peak: $mem_peak,
                cgroup_after: $mem_after },
    pressure: { arc_before: $arc_before, swap_used_kb_before: $swap_before_kb,
                mem_available_kb_before: $avail_before_kb },
    release_seconds: ($release_ms/1000)
  }' | tee -a "${OUT}"
