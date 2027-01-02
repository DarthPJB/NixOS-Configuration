#!/usr/bin/env bash
# linda-llm-diag — read-only metrics for Ollama + OpenCode2 on LINDA.
#
# Purpose: diagnose "session attempting CPU inference / recorded timeout"
# reports without disturbing the thing being measured.
#
# READ-ONLY CONTRACT (hard guarantee):
#   * Never POSTs to /api/generate, /api/chat, /v1/chat/completions or any
#     other inference endpoint. Never sends keep_alive / unload requests.
#   * Ollama HTTP use is limited to GET /api/version, GET /api/ps,
#     GET /api/tags and POST /api/show (metadata only; does not load a
#     model — verified ~5 ms responses while a runner is saturated).
#   * No systemctl mutations, no signals, no file writes outside --out DIR.
#   * OpenCode2 state is read via its plain-text log and, when sqlite3 is
#     present, a `mode=ro` SQLite URI with SELECTs only.
#   * Everything else is /proc, ps, ss, journalctl (read), systemctl show.
#
# Usage:
#   nix run .#linda-llm-diag                       # from the repo root
#   nix run .#linda-llm-diag -- --hours 6           # wider journal window
#   nix run .#linda-llm-diag -- --watch 10          # sample live state /10s
#   nix run .#linda-llm-diag -- --out /tmp/diag1    # + report/json snapshots
#   nix run .#linda-llm-diag -- --repo PATH         # declarative-config root
#
# Exit status: 0 on completion (missing pieces are reported, not fatal),
# 2 on bad arguments, 1 with --strict if the Ollama API is unreachable.

set -uo pipefail

OLLAMA_HOST="${DIAG_OLLAMA_HOST:-10.88.127.88}"
OLLAMA_PORT="${DIAG_OLLAMA_PORT:-11434}" # cpu 11434, cuda 11435, vulkan 11436
OPENCODE_PORT=4108
HOURS=2
WATCH=0
OUT_DIR=""
REPO_DIR=""
STRICT=0
NO_SHOW=0
OLLAMA_BASE="http://${OLLAMA_HOST}:${OLLAMA_PORT}"

usage() {
  cat <<'EOF'
linda-llm-diag — read-only Ollama/OpenCode2 metrics (LINDA)

Options:
  --hours N       journal look-back window in hours (default 2)
  --watch SEC     repeat a one-line live sample every SEC seconds (Ctrl-C exits)
  --out DIR       also write report.txt, summary.json, api-ps.json,
                  api-tags.json and the filtered journal excerpt into DIR
  --repo PATH     NixOS-Configuration checkout for the declarative section
                  (default: ./ if it looks like the repo, else the LINDA path)
  --ollama-host IP  Ollama address (default 10.88.127.88, env DIAG_OLLAMA_HOST)
  --no-show       skip POST /api/show metadata calls
  --strict        exit 1 if the Ollama API is unreachable
  -h, --help      this text

Guarantee: no inference requests, no model load/unload, no service or
config changes. See the header of scripts/linda-llm-diag.sh.
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --hours) HOURS="${2:?--hours needs a value}"; shift 2 ;;
    --watch) WATCH="${2:?--watch needs a value}"; shift 2 ;;
    --out) OUT_DIR="${2:?--out needs a value}"; shift 2 ;;
    --repo) REPO_DIR="${2:?--repo needs a value}"; shift 2 ;;
    --ollama-host) OLLAMA_HOST="$2"; OLLAMA_BASE="http://${OLLAMA_HOST}:${OLLAMA_PORT}"; shift 2 ;;
    --no-show) NO_SHOW=1; shift ;;
    --strict) STRICT=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

have() { command -v "$1" >/dev/null 2>&1; }
section() { printf '\n=== %s ===\n' "$1"; }
note() { printf '[note] %s\n' "$*"; }
missing() { printf '[unavailable] %s\n' "$*"; }
curl_ollama() { curl -sS -m 5 --connect-timeout 2 "$@"; }

# Scalars filled in by sections, reused by the heuristic summary + JSON.
RUN_MODEL=""
RUN_CTX=""
RUN_SIZE=""
RUN_VRAM=""
COUNT_500_5M=0
COUNT_RELOAD_CPU=0
COUNT_RELOAD_GPU=0
RELOAD_BLOBS=""
LATEST_PROMPT_LINE=""
API_OK=0

tmp_journal=""
cleanup() {
  if [ -n "$tmp_journal" ] && [ -f "$tmp_journal" ]; then rm -f "$tmp_journal"; fi
  true
}
trap cleanup EXIT INT TERM

collect_journal() {
  tmp_journal="$(mktemp)" || return 1
  if have journalctl; then
    journalctl -u 'ollama-*.service' --since "-${HOURS} hours" --no-pager --output=short-iso 2>/dev/null \
      | grep -E 'POST +"/v1/|prompt eval time|eval time =|new prompt|prompt processing|reloading model|loaded runners|aborting chat|Load failed' \
      > "$tmp_journal" 2>/dev/null || true
  fi
  [ -s "$tmp_journal" ]
}

sec_host() {
  section "host"
  if have hostname; then hostname; fi
  printf 'date (local/UTC): %s / %s\n' "$(date '+%Y-%m-%d %H:%M:%S %Z')" "$(date -u '+%Y-%m-%d %H:%M:%S UTC')"
  if have uptime; then uptime; fi
  printf 'loadavg: %s\n' "$(cat /proc/loadavg 2>/dev/null || echo "?")"
  printf 'cpus: %s\n' "$(nproc 2>/dev/null || echo "?")"
  if have lscpu; then
    lscpu 2>/dev/null | grep -E 'Model name|CPU\(s\):|Thread\(s\) per core|Core\(s\) per socket' | sed 's/^/lscpu: /' || true
  elif [ -r /proc/cpuinfo ]; then
    grep -m1 'model name' /proc/cpuinfo | sed 's/^/cpuinfo: /' || true
  fi
  if have free; then free -h | sed 's/^/mem: /'; fi
}

sec_declarative() {
  section "declarative config (working tree as-is; uncommitted edits included)"
  local repo=""
  if [ -n "$REPO_DIR" ]; then
    repo="$REPO_DIR"
  elif [ -f ./services/ollama.nix ]; then
    repo="."
  elif [ -f /speed-storage/bargman-tech/NixOS-Configuration/services/ollama.nix ]; then
    repo="/speed-storage/bargman-tech/NixOS-Configuration"
  else
    note "no NixOS-Configuration checkout found; declarative section skipped (use --repo PATH)"
    return 0
  fi
  printf 'repo: %s\n' "$repo"
  local f
  for f in services/ollama.nix services/linda-ollama-models.nix services/litellm-backends.nix \
           machines/LINDA/default.nix machines/LINDA/fleet.nix machines/LINDA/heartbeat-flow.nix; do
    if [ -f "$repo/$f" ]; then
      printf -- '-- %s (%s)\n' "$f" "$(stat -c '%y' "$repo/$f" 2>/dev/null || echo '?')"
      have sha256sum && sha256sum "$repo/$f" 2>/dev/null | sed 's/^/   sha256: /'
    else
      printf -- '-- %s [missing]\n' "$f"
    fi
  done
  if [ -f "$repo/services/ollama.nix" ]; then
    printf '\nkey lines — services/ollama.nix:\n'
    grep -nE 'OLLAMA_(MAX_LOADED_MODELS|NUM_PARALLEL|KEEP_ALIVE|LOAD_TIMEOUT|KV_CACHE_TYPE)|MemoryMax|MemoryHigh|ollama-cpu|port =|host =' \
      "$repo/services/ollama.nix" 2>/dev/null | sed 's/^/  /' || true
  fi
  if [ -f "$repo/services/linda-ollama-models.nix" ]; then
    printf 'key lines — services/linda-ollama-models.nix (hot CPU profile):\n'
    grep -n -A8 'linda-ornith15-9b-cpu-64k = {' "$repo/services/linda-ollama-models.nix" 2>/dev/null | sed 's/^/  /' || true
    printf 'key lines — services/linda-ollama-models.nix (GPU profile):\n'
    grep -n -A8 'linda-ornith15-9b-gpu-128k = {' "$repo/services/linda-ollama-models.nix" 2>/dev/null | sed 's/^/  /' || true
  fi
  if [ -f "$repo/services/litellm-backends.nix" ]; then
    printf 'key lines — services/litellm-backends.nix (timeout wiring):\n'
    grep -nE 'timeout|10\.88\.127\.88' "$repo/services/litellm-backends.nix" 2>/dev/null | head -n 12 | sed 's/^/  /' || true
  fi
  if [ -f "$repo/machines/LINDA/default.nix" ]; then
    printf 'key lines — machines/LINDA/default.nix (package + opencode-fleet):\n'
    grep -nE 'ollama-cuda|services\.opencode-fleet|heartbeat\.enable|userService|port = 4108' \
      "$repo/machines/LINDA/default.nix" 2>/dev/null | sed 's/^/  /' || true
  fi
  if [ -f "$repo/machines/LINDA/heartbeat-flow.nix" ]; then
    printf 'key lines — machines/LINDA/heartbeat-flow.nix (seat):\n'
    grep -nE 'seat|concurrency' "$repo/machines/LINDA/heartbeat-flow.nix" 2>/dev/null | sed 's/^/  /' || true
  fi
}

sec_services() {
  section "systemd services"
  if have systemctl; then
    printf -- '-- ollama daemons\n'
    systemctl show ollama-cpu.service ollama-cuda.service ollama-vulkan.service -p Id,ActiveState,SubState,MainPID,MemoryCurrent,MemoryHigh,MemoryMax,ActiveEnterTimestamp,NRestarts 2>/dev/null | sed 's/^/  /' || missing "systemctl show ollama daemons"
    printf -- '-- ollama profile oneshots (last run)\n'
    local u
    for u in ollama-local-models ollama-cpu-profiles ollama-cpu-hot ollama-cuda-seed ollama-cuda-profiles; do
      systemctl show "${u}.service" -p Id,ActiveState,SubState,ExecMainStatus,InactiveExitTimestamp 2>/dev/null | sed 's/^/  /' || true
    done
    printf -- '-- opencode-v2.service (--user)\n'
    systemctl --user show opencode-v2.service -p Id,ActiveState,SubState,MainPID,MemoryCurrent,ActiveEnterTimestamp 2>/dev/null | sed 's/^/  /' \
      || note "no --user opencode-v2.service visible from this session"
  else
    missing "systemctl"
  fi
}

sec_processes() {
  section "processes (ollama / llama-server / opencode)"
  if have ps && have pgrep; then
    local pids
    pids="$(pgrep -f 'ollama|llama-server|opencode' 2>/dev/null | sort -un | tr '\n' ',' | sed 's/,$//' || true)"
    if [ -n "$pids" ]; then
      ps -o pid,ppid,user,%cpu,%mem,rss,etime,time,stat,cmd -p "$pids" --sort=-%cpu 2>/dev/null \
        | head -n 30 | cut -c1-260 | sed 's/^/  /' || true
    else
      note "no ollama/llama-server/opencode processes matched"
    fi
  fi
  if have pgrep; then
    local pid cmdline
    for pid in $(pgrep -f 'llama-server' 2>/dev/null || true); do
      printf -- '-- llama-server pid=%s\n' "$pid"
      if [ -r "/proc/$pid/cmdline" ]; then
        cmdline="$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null)"
        printf '  args: %s\n' "$cmdline" | cut -c1-300
        printf '  -t (threads): %s  -ngl (GPU layers): %s  -c (ctx): %s  -np: %s\n' \
          "$(printf '%s' "$cmdline" | grep -oE -- '-t [0-9]+' | head -1)" \
          "$(printf '%s' "$cmdline" | grep -oE -- '-ngl [0-9]+' | head -1)" \
          "$(printf '%s' "$cmdline" | grep -oE -- '-c [0-9]+' | head -1)" \
          "$(printf '%s' "$cmdline" | grep -oE -- '-np [0-9]+' | head -1)"
        printf '  model blob: %s  mmproj: %s\n' \
          "$(printf '%s' "$cmdline" | grep -oE 'sha256-[0-9a-f]{12}' | head -1)" \
          "$(printf '%s' "$cmdline" | grep -oE -- '--mmproj [^ ]+' | head -1)"
      fi
      if [ -r "/proc/$pid/status" ]; then
        grep -E '^(Threads|VmRSS|VmSize):' "/proc/$pid/status" 2>/dev/null | sed 's/^/  /' || true
      fi
    done
  fi
}

sec_api() {
  section "ollama API (GET version/ps/tags + metadata show only)"
  if ! have curl; then missing "curl"; return 0; fi
  if ! have jq; then missing "jq (install via the nix app runtime; bare-shell runs need jq on PATH)"; return 0; fi
  local ver ps_json tags_json
  ver="$(curl_ollama -sf "$OLLAMA_BASE/api/version" 2>/dev/null)" || ver=""
  if [ -z "$ver" ]; then
    printf '[fail] GET %s/api/version unreachable\n' "$OLLAMA_BASE"
    [ "$STRICT" = 1 ] && exit 1
    return 0
  fi
  API_OK=1
  printf 'version: %s\n' "$(printf '%s' "$ver" | jq -r '.version // "?"' 2>/dev/null)"
  ps_json="$(curl_ollama -sf "$OLLAMA_BASE/api/ps" 2>/dev/null)" || ps_json=""
  if [ -n "$OUT_DIR" ]; then printf '%s' "$ps_json" > "$OUT_DIR/api-ps.json" 2>/dev/null || true; fi
  if [ -z "$ps_json" ]; then
    note "GET /api/ps returned nothing"
  else
    printf 'running models (/api/ps):\n'
    printf '%s' "$ps_json" | jq -r '.models[]? | "  \(.name) size=\(.size) size_vram=\(.size_vram) ctx=\(.context_length) runner=\(.runner) expires=\(.expires_at)"' 2>/dev/null || true
    RUN_MODEL="$(printf '%s' "$ps_json" | jq -r '.models[0].name // ""' 2>/dev/null)"
    RUN_CTX="$(printf '%s' "$ps_json" | jq -r '.models[0].context_length // ""' 2>/dev/null)"
    RUN_SIZE="$(printf '%s' "$ps_json" | jq -r '.models[0].size // ""' 2>/dev/null)"
    RUN_VRAM="$(printf '%s' "$ps_json" | jq -r '.models[0].size_vram // ""' 2>/dev/null)"
    if [ -z "$RUN_MODEL" ]; then printf '  (no model resident)\n'; fi
  fi
  tags_json="$(curl_ollama -sf "$OLLAMA_BASE/api/tags" 2>/dev/null)" || tags_json=""
  if [ -n "$OUT_DIR" ]; then printf '%s' "$tags_json" > "$OUT_DIR/api-tags.json" 2>/dev/null || true; fi
  if [ -n "$tags_json" ]; then
    printf 'installed tags: %s\n' "$(printf '%s' "$tags_json" | jq -r '.models | length' 2>/dev/null)"
    printf '%s' "$tags_json" | jq -r '.models[]? | "  \(.name) ctx=\(.details.context_length // "?") quant=\(.details.quantization_level // "?")"' 2>/dev/null | head -n 40 || true
  fi
  if [ "$NO_SHOW" = 0 ]; then
    local tag show
    local -a show_tags=("linda-ornith15-9b-cpu-64k" "linda-ornith15-9b-gpu-128k")
    [ -n "$RUN_MODEL" ] && show_tags+=("${RUN_MODEL%%:*}")
    for tag in "${show_tags[@]}"; do
      [ -z "$tag" ] && continue
      show="$(curl_ollama -sf -X POST "$OLLAMA_BASE/api/show" -d "{\"model\":\"$tag\"}" 2>/dev/null)" || show=""
      [ -z "$show" ] && continue
      printf 'show %s parameters:\n' "$tag"
      printf '%s' "$show" | jq -r '.parameters // ""' 2>/dev/null | grep -E 'num_ctx|num_thread|num_gpu|temperature' | sed 's/^/    /' || true
      printf '%s' "$show" | jq -r '"    serve_ctx=\(.serving_context_length // "?") parent=\(.details.parent_model // "?") caps=\(.capabilities|join(","))"' 2>/dev/null || true
    done
  fi
}

sec_gpu() {
  section "GPU"
  local smi=""
  if have nvidia-smi; then smi="$(command -v nvidia-smi)";
  elif [ -x /run/current-system/sw/bin/nvidia-smi ]; then smi=/run/current-system/sw/bin/nvidia-smi; fi
  if [ -n "$smi" ]; then
    "$smi" --query-gpu=name,memory.used,memory.total,utilization.gpu,utilization.memory,power.draw,temperature.gpu --format=csv 2>/dev/null | sed 's/^/  /' || true
    "$smi" --query-compute-apps=pid,process_name,used_memory --format=csv 2>/dev/null | sed 's/^/  compute-apps: /' || true
  else
    note "nvidia-smi not found (GPU may be VFIO-bound to a VM, or driver tools absent)"
  fi
}

sec_network() {
  section "network (established to ollama/opencode ports)"
  if have ss; then
    printf -- '-- listening\n'
    ss -tlnp 2>/dev/null | grep -E ":(${OLLAMA_PORT}|${OPENCODE_PORT})[[:space:]]" | sed 's/^/  /' || note "no listening sockets matched (ss may need privileges for pid column)"
    printf -- '-- established (peer summary for :%s)\n' "$OLLAMA_PORT"
    ss -tn 2>/dev/null | grep -E ":${OLLAMA_PORT}[[:space:]]" | awk '{print $4" -> "$5}' | sort | uniq -c | sed 's/^/  /' || true
    printf -- '-- opencode server :%s established\n' "$OPENCODE_PORT"
    ss -tnp 2>/dev/null | grep -E ":${OPENCODE_PORT}[[:space:]]" | head -n 15 | cut -c1-220 | sed 's/^/  /' || true
  else
    missing "ss (iproute2)"
  fi
}

sec_journal() {
  section "ollama journal (last ${HOURS}h, filtered excerpt)"
  if ! collect_journal; then
    note "no filtered journal lines in window (service idle, journal unavailable, or window too narrow)"
    return 0
  fi
  printf 'filtered lines: %s\n' "$(wc -l < "$tmp_journal")"
  local posts
  posts="$(grep -E 'POST +"/v1/' "$tmp_journal" 2>/dev/null || true)"
  if [ -n "$posts" ]; then
    printf 'chat completion outcomes by status:\n'
    printf '%s\n' "$posts" | grep -oE '\| *[0-9]{3} *\|' | sort | uniq -c | sed 's/^/  /' || true
    COUNT_500_5M="$(printf '%s\n' "$posts" | grep -cE '\| +(499|500) +\| +5m' || true)"
    printf '  near-300s timeouts (499/500 at 5m*): %s\n' "$COUNT_500_5M"
    printf '  latest completions:\n'
    printf '%s\n' "$posts" | tail -n 12 | sed 's/^/    /' || true
  else
    note "no /v1 chat completions in window"
  fi
  printf 'runner reloads (same-blob switch = full reload + cache loss):\n'
  COUNT_RELOAD_CPU="$(grep -c 'reloading model.*linda-ornith15-9b-cpu-64k' "$tmp_journal" 2>/dev/null || true)"
  COUNT_RELOAD_GPU="$(grep -c 'reloading model.*linda-ornith15-9b-gpu-128k' "$tmp_journal" 2>/dev/null || true)"
  printf '  cpu-64k reloads: %s   gpu-128k reloads: %s\n' "$COUNT_RELOAD_CPU" "$COUNT_RELOAD_GPU"
  RELOAD_BLOBS="$(grep -oE 'reloading model.*runner\.model=[^ ]+' "$tmp_journal" 2>/dev/null | grep -oE 'sha256-[0-9a-f]+' | sort -u | tr '\n' ' ' || true)"
  printf '  distinct runner blobs in reloads: %s\n' "${RELOAD_BLOBS:-none}"
  printf 'moments of interest (aborts / failed loads):\n'
  { grep -E 'aborting chat|Load failed' "$tmp_journal" 2>/dev/null || true; } | tail -n 8 | sed 's/^/  /' || true
  printf 'latest prompt tasks (new prompt token counts):\n'
  { grep -E 'new prompt' "$tmp_journal" 2>/dev/null || true; } | tail -n 10 | sed 's/^/  /' || true
  printf 'latest prompt-eval timings (prefill):\n'
  { grep -E 'prompt eval time' "$tmp_journal" 2>/dev/null || true; } | tail -n 8 | sed 's/^/  /' || true
  printf 'latest decode timings:\n'
  { grep -E 'eval time =' "$tmp_journal" 2>/dev/null | grep -v 'prompt eval' || true; } | tail -n 8 | sed 's/^/  /' || true
  LATEST_PROMPT_LINE="$(grep -E 'prompt processing' "$tmp_journal" 2>/dev/null | tail -n 1 || true)"
  case "$LATEST_PROMPT_LINE" in
    *"progress = 1.00"*)
      printf 'latest prefill (completed):\n  %s\n' "$LATEST_PROMPT_LINE"
      LATEST_PROMPT_LINE=""
      ;;
  esac
  if [ -n "$LATEST_PROMPT_LINE" ]; then
    printf 'latest in-flight prefill progress:\n  %s\n' "$LATEST_PROMPT_LINE"
    if have awk; then
      printf '%s' "$LATEST_PROMPT_LINE" | awk '{
        nt=""; prog=""; rate="";
        for(i=1;i<=NF;i++){
          if($i=="n_tokens" && $(i+1)=="=") nt=$(i+2);
          if($i=="progress" && $(i+1)=="=") prog=$(i+2);
          if($i=="/" && rate=="") rate=$(i+1);
        }
        gsub(/,/,"",nt); gsub(/,/,"",prog); gsub(/,/,"",rate);
        if(nt!="" && rate!="" && prog!=""){
          total=nt/prog; remain=total-nt;
          eta=(rate>0)?remain/rate:0;
          printf "  [heuristic] prefill %.0f/%.0f tok at %s tok/s -> ~%.0fs of prefill left (rate is decaying; treat as a floor)\n", nt, total, rate, eta;
        }
      }' | sed 's/^/  /' || true
    fi
  fi
  if [ -n "$OUT_DIR" ]; then cp "$tmp_journal" "$OUT_DIR/journal-filtered.txt" 2>/dev/null || true; fi
}

sec_opencode() {
  section "opencode2 (log + state DB, read-only)"
  local log="/var/lib/opencode2/log/opencode.log"
  if [ -r "$log" ]; then
    printf 'log: %s (%s bytes)\n' "$log" "$(stat -c %s "$log" 2>/dev/null || echo '?')"
    printf 'timeout lines (all-time count in file): %s\n' "$(grep -ciE 'timed out|timeout' "$log" 2>/dev/null || echo 0)"
    grep -iE 'timed out|timeout' "$log" 2>/dev/null | tail -n 10 | cut -c1-300 | sed 's/^/  /' || true
  else
    note "opencode log not readable at $log"
  fi
  if [ -e /var/lib/opencode2/opencode.db ]; then
    local dbf
    for dbf in /var/lib/opencode2/opencode.db*; do
      [ -e "$dbf" ] && stat -c 'db: %n %s bytes mtime=%y' "$dbf" 2>/dev/null || true
    done
    if have sqlite3; then
      printf 'recent sessions (sqlite mode=ro, SELECT only):\n'
      timeout 10 sqlite3 -readonly -cmd '.timeout 3000' 'file:/var/lib/opencode2/opencode.db?mode=ro' \
        "SELECT substr(id,1,30) || ' agent=' || coalesce(agent,'?') || ' model=' || coalesce(substr(model,1,90),'?') || ' updated=' || datetime(time_updated/1000,'unixepoch') FROM session_v2 ORDER BY time_updated DESC LIMIT 8;" 2>/dev/null | sed 's/^/  /' || note "sqlite session query failed (DB locked or schema changed)"
      printf 'session messages containing timed-out (last 24h): '
      timeout 15 sqlite3 -readonly -cmd '.timeout 5000' 'file:/var/lib/opencode2/opencode.db?mode=ro' \
        "SELECT count(*) FROM session_message WHERE time_created > (strftime('%s','now')-86400)*1000 AND lower(data) LIKE '%timed out%';" 2>/dev/null || printf '(query failed)'
      printf '\n'
    else
      note "sqlite3 not on PATH; DB section skipped (the nix app bundles it)"
    fi
  else
    note "no /var/lib/opencode2/opencode.db found"
  fi
}

sec_heuristics() {
  section "heuristic flags (derived from the sections above)"
  local flagged=0
  if [ "$COUNT_500_5M" != "0" ] && [ -n "$COUNT_500_5M" ]; then
    printf '[flag] %s chat request(s) ended 499/500 at ~5m0s in window: signature of the LiteLLM per-deployment 300s timeout (linda-ollama-models.nix sets timeout=300 for the cpu-64k profile).\n' "$COUNT_500_5M"
    flagged=1
  fi
  if [ -n "$RELOAD_BLOBS" ]; then
    local nblobs
    nblobs="$(printf '%s' "$RELOAD_BLOBS" | wc -w)"
    if [ "$nblobs" = "1" ] && { [ "${COUNT_RELOAD_CPU:-0}" != "0" ] && [ "${COUNT_RELOAD_GPU:-0}" != "0" ]; }; then
      printf '[flag] cpu-64k and gpu-128k reloads share ONE weights blob (%s): every switch is a full runner reload (runner options changed) that discards KV/prompt cache and restarts prefill from zero. The byte-different clone design (ollama-clone-profiles) is not in effect for these tags.\n' "$RELOAD_BLOBS"
      flagged=1
    fi
  fi
  if [ -n "$LATEST_PROMPT_LINE" ]; then
    printf '[flag] a prefill was in flight at collection time; compare its token rate against the 300s budget: at ~60 tok/s a 17k-token prompt needs ~280s of prefill alone, before any decode.\n'
    flagged=1
  fi
  if [ "$RUN_VRAM" = "0" ] && [ -n "$RUN_MODEL" ]; then
    printf '[flag] running model %s has size_vram=0 (pure CPU runner; -ngl 0). GPU lanes for the same weights exist in the catalogue (num_gpu=33).\n' "$RUN_MODEL"
    flagged=1
  fi
  [ "$flagged" = 0 ] && printf '(none)\n'
  true
}

write_summary() {
  [ -z "$OUT_DIR" ] && return 0
  if have jq; then
    jq -n \
      --arg ts "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" \
      --arg host "$(hostname 2>/dev/null || echo '?')" \
      --arg model "$RUN_MODEL" \
      --arg ctx "$RUN_CTX" \
      --argjson timeouts_5m "${COUNT_500_5M:-0}" \
      --argjson reloads_cpu "${COUNT_RELOAD_CPU:-0}" \
      --argjson reloads_gpu "${COUNT_RELOAD_GPU:-0}" \
      --arg reload_blobs "$RELOAD_BLOBS" \
      --arg size_bytes "$RUN_SIZE" \
      --argjson api_ok "$API_OK" \
      --arg loadavg "$(awk '{print $1}' /proc/loadavg 2>/dev/null || echo '?')" \
      '{ts:$ts, host:$host, running_model:$model, context:$ctx, size_bytes:$size_bytes,
        api_ok:$api_ok, loadavg_1m:$loadavg,
        timeouts_5m:$timeouts_5m, reloads_cpu_64k:$reloads_cpu, reloads_gpu_128k:$reloads_gpu,
        reload_blobs:$reload_blobs}' > "$OUT_DIR/summary.json" 2>/dev/null || true
  fi
}

sample_line() {
  local load1="" top="" model=""
  load1="$(awk '{print $1}' /proc/loadavg 2>/dev/null || echo '?')"
  if have ps && have pgrep; then
    local lpid
    lpid="$(pgrep -n -f 'llama-server' 2>/dev/null || true)"
    if [ -n "$lpid" ]; then
      top="$(ps -o pid,%cpu,rss,cmd -p "$lpid" 2>/dev/null | tail -n 1 | cut -c1-160 || true)"
    fi
  fi
  if have curl && have jq; then
    model="$(curl_ollama -sf "$OLLAMA_BASE/api/ps" 2>/dev/null | jq -r '.models[0].name // "(none resident)"' 2>/dev/null || echo '?')"
  fi
  printf '%s load1=%s model=%s\n  top: %s\n' "$(date -u '+%H:%M:%S UTC')" "$load1" "$model" "${top:-none}"
}

main() {
  if [ -n "$OUT_DIR" ]; then
    mkdir -p "$OUT_DIR" || { echo "cannot create --out dir: $OUT_DIR" >&2; exit 2; }
  fi
  printf 'linda-llm-diag — read-only Ollama/OpenCode2 metrics\n'
  printf 'ollama: %s  opencode2 port: %s  journal window: %sh\n' "$OLLAMA_BASE" "$OPENCODE_PORT" "$HOURS"
  printf 'contract: no inference POSTs, no load/unload, no service/config writes.\n'
  sec_host
  sec_declarative
  sec_services
  sec_processes
  sec_api
  sec_gpu
  sec_network
  sec_journal
  sec_opencode
  sec_heuristics
  write_summary
  if [ -n "$OUT_DIR" ]; then printf '\nartifacts in %s: report.txt (this output), summary.json, api-ps.json, api-tags.json, journal-filtered.txt\n' "$OUT_DIR"; fi
}

if [ "$WATCH" -gt 0 ]; then
  printf 'watch mode: sampling every %ss (read-only; Ctrl-C to stop)\n' "$WATCH"
  while true; do
    sample_line
    sleep "$WATCH"
  done
else
  if [ -n "$OUT_DIR" ]; then
    # Create the dir before the pipeline starts, or tee races main()'s mkdir.
    mkdir -p "$OUT_DIR" || { echo "cannot create --out dir: $OUT_DIR" >&2; exit 2; }
    main 2>&1 | tee "$OUT_DIR/report.txt"
  else
    main
  fi
fi
