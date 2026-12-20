{ lib
, pkgs_llm
, ...
}:
let
  # Tags and context geometry are shared with the LiteLLM catalogue
  # (services/litellm-backends.nix) so routes and created tags cannot skew.
  profiles = import ./linda-ollama-models.nix;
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
      OLLAMA_MAX_LOADED_MODELS = "1";
      OLLAMA_NUM_PARALLEL = "1";
      OLLAMA_KEEP_ALIVE = "1h"; # Unload after 1 hour idle — fleetwide standard
      OLLAMA_LOAD_TIMEOUT = "20m"; # Allow large models to load without connection drop
    };
  };

  # Per-profile Modelfiles. num_ctx is the whole budget (input + output);
  # num_thread is llama.cpp -t, the CPU core count handed to each model at
  # load. Warm tier stays small (D-02/D-11): ornith at 128k measured 11.3 GB
  # RSS, over the 10 GB warm budget.
  environment.etc = lib.mapAttrs'
    (_: p: lib.nameValuePair "ollama/modelfiles/${p.tag}" {
      text = ''
        FROM ${p.base}
        PARAMETER num_ctx ${toString p.numCtx}
        PARAMETER num_thread ${toString p.numThread}
      '';
    })
    profiles;

  # One-shot: materialise created tags for bases already on disk.
  # It never triggers a pull: `ollama create` would otherwise download a
  # missing base (and block the whole loop, starving later profiles), so a
  # missing base is skipped and reported instead. Pulls stay with
  # ollama-model-loader, which this unit no longer starts.
  systemd.services.ollama-create-profiles = {
    description = "Materialise LINDA Ollama Modelfiles";
    after = [ "ollama.service" ];
    wants = [ "ollama.service" ];
    wantedBy = [ ];
    serviceConfig.Type = "oneshot";
    environment = { HOME = "/root"; };
    script = ''
      set -uo pipefail
      export OLLAMA_HOST="http://10.88.127.88:11434"
      failed=0
      for f in /etc/ollama/modelfiles/*; do
        name="$(basename "$f")"
        base="$(${lib.getExe' pkgs_llm.gnused "sed"} -n 's/^FROM //p' "$f")"
        if ! ${lib.getExe pkgs_llm.ollama-cpu} show "$base" >/dev/null 2>&1; then
          echo "skipped: $name (base $base not local; run ollama-model-loader first)" >&2
          failed=$((failed + 1))
          continue
        fi
        if ! ${lib.getExe pkgs_llm.ollama-cpu} create "$name" -f "$f"; then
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

  # Ollama daemon starts at boot (no model loaded by default — models are
  # loaded on-demand via keep_alive or explicit request).
  # Model-loader remains manual-start: operators explicitly pull models.
  systemd.services.ollama-model-loader.wantedBy = lib.mkForce [ ];
  systemd.services.ollama.serviceConfig = {
    MemoryMax = "105G";
    MemoryHigh = "85G";
  };
}
