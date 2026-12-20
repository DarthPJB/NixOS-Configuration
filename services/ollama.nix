{ lib
, pkgs_llm
, ...
}:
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
    loadModels = [
      "ornith-1.5:9b"
      "qwen4:35b-a3b"
      "inkling-2-mini"
    ];

    # Host limits only — not model policy. CPU cores are assigned per model
    # via num_thread in the Modelfiles below, not here.
    environmentVariables = {
      OLLAMA_MAX_LOADED_MODELS = "1";
      OLLAMA_NUM_PARALLEL = "1";
      OLLAMA_KEEP_ALIVE = "1h"; # Unload after 1 hour idle — fleetwide standard
      OLLAMA_LOAD_TIMEOUT = "20m"; # Allow large models to load without connection drop
    };
  };

  # Per-model Modelfiles. num_thread is llama.cpp -t: the CPU core count handed
  # to each model at load. Tuned per family, not per daemon.
  # Warm tier: small context (D-02/D-11). 128k measured at 11.3 GB RSS (>10 GB
  # warm budget) so default is kept small; raise only by explicit route/profile.
  # num_ctx is the whole budget: the gateway advertises input + output = 32768.
  environment.etc."ollama/modelfiles/linda-ornith15-9b-32k".text = ''
    FROM ornith-1.5:9b
    PARAMETER num_ctx 32768
    PARAMETER num_thread 38
  '';

  # Heavy agentic MoE: 128K context (D-10 agentic minimum). num_ctx is the
  # whole budget: the gateway advertises input + output = 131072.
  environment.etc."ollama/modelfiles/linda-qwen4-35b-a3b-128k".text = ''
    FROM qwen4:35b-a3b
    PARAMETER num_ctx 131072
    PARAMETER num_thread 48
  '';

  # Test candidate (Thinking Machines Inkling 2 Mini, 26B/5.4B active MoE).
  # num_ctx is the whole budget: the gateway advertises input + output = 131072.
  environment.etc."ollama/modelfiles/linda-inkling2-mini-128k".text = ''
    FROM inkling-2-mini
    PARAMETER num_ctx 131072
    PARAMETER num_thread 48
  '';

  # One-shot: materialise created tags after blobs exist.
  systemd.services.ollama-create-profiles = {
    description = "Materialise LINDA Ollama Modelfiles";
    after = [ "ollama.service" "ollama-model-loader.service" ];
    wants = [ "ollama.service" "ollama-model-loader.service" ];
    wantedBy = [ ];
    serviceConfig.Type = "oneshot";
    environment = { HOME = "/root"; };
    script = ''
      set -euo pipefail
      export OLLAMA_HOST="http://10.88.127.88:11434"
      for f in /etc/ollama/modelfiles/*; do
        name="$(basename "$f")"
        ${lib.getExe pkgs_llm.ollama-cpu} create "$name" -f "$f"
      done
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
