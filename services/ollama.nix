{ config
, lib
, pkgs_llm
, ...
}:
let
  # Tags and context geometry are shared with the LiteLLM catalogue
  # (services/litellm-backends.nix) so routes and created tags cannot skew.
  profiles = import ./linda-ollama-models.nix;

  # Hot models are pinned for the Ollama service lifetime; the rest are cold
  # and expire after OLLAMA_KEEP_ALIVE (1h).
  hotTags = map (p: p.tag) (builtins.filter (p: p.hot or false) (builtins.attrValues profiles));
in
{
  services.ollama = {
    enable = true;
    host = "10.88.127.88"; # WireGuard plane only — not loopback, not all interfaces
    port = 11434;
    package = pkgs_llm.ollama-cpu;
    modelsDir = "/speed-storage/ollama";

    # Disk catalog only. model-loader stays off at boot.
    # Selection rationale: documentation/linda-inference-on-demand.md (2026-12-13
    # bench). qwen4 = best long-context MoE on this CPU; ornith-1.5 = warm-tier
    # candidate (small ctx, D-02/D-11); inkling-2-mini = test candidate.
    loadModels = lib.unique (map (p: p.base) (builtins.attrValues profiles));

    # Host limits only — not model policy. CPU cores are assigned per model
    # via num_thread in the Modelfiles below, not here.
    environmentVariables = {
      # Two slots: keeps the hot model (ornith) resident while one cold model
      # loads/runs (D-01/D-02). Memory headroom: ornith 32K ~10 GB plus
      # qwen4 128K ~37 GB is well under the 85G high-water mark.
      OLLAMA_MAX_LOADED_MODELS = "2";
      OLLAMA_NUM_PARALLEL = "1";
      OLLAMA_KEEP_ALIVE = "1h"; # Unload after 1 hour idle — fleetwide standard
      OLLAMA_LOAD_TIMEOUT = "20m"; # Allow large models to load without connection drop
      # Daemon-wide KV quantisation (llama.cpp --cache-type-k/v). Halves KV
      # for every model; required for 128K full-offload on the 12 GiB GPU.
      OLLAMA_KV_CACHE_TYPE = "q8_0";
    };
  };

  # Per-profile Modelfiles. num_ctx is the whole budget (input + output);
  # num_thread is llama.cpp -t, the CPU core count handed to each model at
  # load. Hot CPU tier (D-02/D-11): ornith at 64K - 128k measured 11.3 GB RSS,
  # over the 10 GB warm budget; 64K is the largest tier kept resident.
  environment.etc = lib.mapAttrs'
    (_: p: lib.nameValuePair "ollama/modelfiles/${p.tag}" {
      text = ''
        FROM ${p.base}
        PARAMETER num_ctx ${toString p.numCtx}
        PARAMETER num_thread ${toString p.numThread}
        PARAMETER num_gpu ${toString p.numGpu}
      '';
    })
    profiles;

  # Runs on every Ollama start: materialise created tags for bases already
  # on disk (partOf ollama.service, so a daemon restart re-runs it).
  # It never triggers a pull: `ollama create` would otherwise download a
  # missing base (and block the whole loop, starving later profiles), so a
  # missing base is skipped and reported instead. Pulls stay with
  # ollama-model-loader, which this unit no longer starts.
  systemd.services.ollama-create-profiles = {
    description = "Materialise LINDA Ollama Modelfiles";
    after = [ "ollama.service" ];
    requires = [ "ollama.service" ];
    # Re-runs on every Ollama start/restart, and stops with the daemon.
    partOf = [ "ollama.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig.Type = "oneshot";
    environment = { HOME = "/root"; };
    script = ''
      set -uo pipefail
      export OLLAMA_HOST="http://10.88.127.88:11434"
      tries=0
      until ${lib.getExe pkgs_llm.curl} -sf -m 2 "$OLLAMA_HOST/api/version" >/dev/null; do
        tries=$((tries + 1))
        if [ "$tries" -ge 60 ]; then
          echo "ollama did not become ready" >&2
          exit 1
        fi
        ${lib.getExe' pkgs_llm.coreutils "sleep"} 1
      done
      failed=0
      for f in /etc/ollama/modelfiles/*; do
        name="$(basename "$f")"
        base="$(${lib.getExe' pkgs_llm.gnused "sed"} -n 's/^FROM //p' "$f")"
        if ! ${lib.getExe config.services.ollama.package} show "$base" >/dev/null 2>&1; then
          echo "skipped: $name (base $base not local; run ollama-model-loader first)" >&2
          failed=$((failed + 1))
          continue
        fi
        if ! ${lib.getExe config.services.ollama.package} create "$name" -f "$f"; then
          echo "not materialised: $name" >&2
          failed=$((failed + 1))
        fi
      done
      if [ "$failed" -ne 0 ]; then
        echo "$failed profile(s) could not be materialised" >&2
        exit 1
      fi
    '';
  };

  # Hot models are pinned with keep_alive = -1 for as long as the Ollama
  # service runs; a pin does not prevent eviction under
  # OLLAMA_MAX_LOADED_MODELS pressure (the scheduler ignores expiry).
  systemd.services.ollama-hot-models = lib.mkIf (hotTags != [ ]) {
    description = "Pin hot LINDA Ollama models in memory";
    after = [ "ollama.service" ];
    requires = [ "ollama.service" ];
    partOf = [ "ollama.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    environment = { HOME = "/root"; };
    script = ''
      set -uo pipefail
      host="http://10.88.127.88:11434"
      failed=0
      for tag in ${lib.concatStringsSep " " hotTags}; do
        if ! ${lib.getExe pkgs_llm.curl} -sS --retry 30 --retry-connrefused --retry-delay 2 -m 600 \
          -X POST "$host/api/generate" \
          -H 'Content-Type: application/json' \
          -d "{\"model\":\"$tag\",\"keep_alive\":-1}" >/dev/null; then
          echo "could not pin $tag" >&2
          failed=$((failed + 1))
        fi
      done
      [ "$failed" -eq 0 ] || exit 1
    '';
  };

  # Ollama daemon starts at boot; hot models are loaded by the unit above,
  # cold models are loaded on-demand via keep_alive or explicit request.
  # Model-loader remains manual-start: operators explicitly pull models.
  systemd.services.ollama-model-loader.wantedBy = lib.mkForce [ ];
  systemd.services.ollama.serviceConfig = {
    MemoryMax = "105G";
    MemoryHigh = "85G";
  };
}
