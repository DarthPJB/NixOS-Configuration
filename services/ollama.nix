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
  # Ollama option names for the catalogue sampling keys.
  samplingNames = {
    temperature = "temperature";
    topP = "top_p";
    topK = "top_k";
    minP = "min_p";
    presencePenalty = "presence_penalty";
    repeatPenalty = "repeat_penalty";
  };

  hotTags = map (p: p.tag) (builtins.filter (p: p.hot or false) (builtins.attrValues profiles));

  # Clone profiles are imported by ollama-clone-profiles, not by the
  # Modelfile loop: they duplicate the base manifest with a modified model blob.
  cloneProfiles = lib.filterAttrs (_: p: p.clone or false) profiles;

  # Locally built GGUF base models. ollama create calls os.Chtimes on existing
  # layer blobs, which requires the target to be owned by the unprivileged
  # ollama daemon and reachable under its writable modelsDir. ollama-local-models
  # (running as ollama, never root) hardlinks the canonical source into
  # /speed-storage/ollama/local, imports the base tag if missing, and replaces
  # the content-addressed blob with a symlink to that hardlink. The source
  # inode must be owned by ollama (e.g. `sudo chown ollama:users <source>`);
  # group users + mode 660 keeps John88 write access. These names are excluded
  # from loadModels because they are not registry-pullable.
  localBaseModels = [
    {
      name = "linda-ornith15-9b-nix-q4";
      source = "/speed-storage/bargman-tech/nix-training/work/gguf/ornith15-9b-nix-q4_k_m.gguf";
      path = "/speed-storage/ollama/local/ornith15-9b-nix-q4_k_m.gguf";
      sha256 = "13726114a7de13e4433ca0821268ce156454a0fbbc28186824aa79372afe0597";
    }
    {
      name = "linda-ornith15-9b-builders-r3";
      source = "/speed-storage/bargman-tech/nix-training/work/variants/builders-r3/gguf/builders-r3-q4_k_m.gguf";
      path = "/speed-storage/ollama/local/builders-r3-q4_k_m.gguf";
      sha256 = "677e0311e3ff972a1f25f90951a763d16b64846a90541df248a72bbd77c104d2";
    }
  ];

  localBaseTags = map (m: m.name) localBaseModels;

  localBaseModelfiles = lib.listToAttrs (map
    (m: lib.nameValuePair m.name
      (pkgs_llm.writeText "${m.name}.Modelfile" "FROM ${m.path}\n"))
    localBaseModels);

  # "name" or "name:tag" -> { name, tag = "latest" }.
  splitTag = s:
    let parts = lib.splitString ":" s;
    in {
      name = builtins.head parts;
      tag = if builtins.length parts > 1 then builtins.elemAt parts 1 else "latest";
    };

  modelfileText = p: ''
    FROM ${p.base}
    PARAMETER num_ctx ${toString p.numCtx}
    PARAMETER num_thread ${toString p.numThread}
    PARAMETER num_gpu ${toString p.numGpu}
    ${lib.concatStrings (lib.mapAttrsToList
      (k: v: "PARAMETER ${samplingNames.${k}} ${toString v}\n")
      (p.sampling or { }))}
  '';

  # Params layer for clones (snake_case Ollama option names).
  cloneParams = p: builtins.toJSON (
    {
      num_ctx = p.numCtx;
      num_thread = p.numThread;
      num_gpu = p.numGpu;
    } // lib.mapAttrs' (k: v: lib.nameValuePair samplingNames.${k} v) (p.sampling or { })
  );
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
    loadModels = lib.unique (lib.filter
      (b: !(builtins.elem b localBaseTags))
      (map (p: p.base) (builtins.attrValues profiles)));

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
    (_: p: lib.nameValuePair "ollama/modelfiles/${p.tag}" { text = modelfileText p; })
    (lib.filterAttrs (_: p: !(p.clone or false)) profiles);

  # Import local GGUF base tags and point their content-addressed blobs at the
  # staged files. Runs as the unprivileged ollama user (never root); cheap on
  # repeat boots (staged file + manifest exist, symlink already correct).
  systemd.services.ollama-local-models = {
    description = "Import local GGUF base tags into LINDA Ollama";
    after = [ "ollama.service" ];
    requires = [ "ollama.service" ];
    partOf = [ "ollama.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      User = "ollama";
      Group = "ollama";
    };
    environment = { HOME = "/var/lib/ollama"; };
    script = ''
      set -euo pipefail
      export OLLAMA_HOST="http://10.88.127.88:11434"
      store="/speed-storage/ollama"
      blobs="$store/blobs"
      localDir="$store/local"
      curl=${lib.getExe pkgs_llm.curl}
      ollama=${lib.getExe config.services.ollama.package}
      ln=${lib.getExe' pkgs_llm.coreutils "ln"}
      mkdir=${lib.getExe' pkgs_llm.coreutils "mkdir"}
      rm=${lib.getExe' pkgs_llm.coreutils "rm"}
      readlink=${lib.getExe' pkgs_llm.coreutils "readlink"}
      sleep=${lib.getExe' pkgs_llm.coreutils "sleep"}
      $mkdir -p "$localDir"
      tries=0
      until $curl -sf -m 2 "$OLLAMA_HOST/api/version" >/dev/null; do
        tries=$((tries + 1))
        if [ "$tries" -ge 60 ]; then
          echo "ollama did not become ready" >&2
          exit 1
        fi
        $sleep 1
      done
      ${lib.concatStrings (map (m: ''
        tag=${lib.escapeShellArg m.name}
        source=${lib.escapeShellArg m.source}
        gguf=${lib.escapeShellArg m.path}
        blob="$blobs/sha256-${m.sha256}"
        if [ ! -f "$gguf" ] && [ -f "$source" ]; then
          if ! $ln "$source" "$gguf"; then
            echo "cannot hardlink $source -> $gguf (source inode must be owned by ollama)" >&2
            exit 1
          fi
        fi
        if [ ! -f "$gguf" ]; then
          echo "skipped: $tag (missing $source)" >&2
        else
          if ! $ollama show "$tag" >/dev/null 2>&1; then
            $ollama create "$tag" -f ${lib.escapeShellArg localBaseModelfiles.${m.name}}
          fi
          if [ ! -L "$blob" ] || [ "$($readlink "$blob")" != "$gguf" ]; then
            $rm -f "$blob"
            $ln -s "$gguf" "$blob"
          fi
        fi
      '') localBaseModels)}
    '';
  };

  # Runs on every Ollama start: materialise created tags for bases already
  # on disk (partOf ollama.service, so a daemon restart re-runs it).
  # It never triggers a pull: `ollama create` would otherwise download a
  # missing base (and block the whole loop, starving later profiles), so a
  # missing base is skipped and reported instead. Pulls stay with
  # ollama-model-loader, which this unit no longer starts.
  systemd.services.ollama-create-profiles = {
    description = "Materialise LINDA Ollama Modelfiles";
    after = [ "ollama.service" "ollama-local-models.service" ];
    wants = [ "ollama-local-models.service" ];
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

  # Byte-different clones: Ollama keys runners by model blob path, so two tags
  # over the same GGUF can never be resident together. A clone copies the base
  # manifest, swaps the model layer for a marker-appended copy of the blob (new
  # SHA-256, identical weights, projector and template preserved) and replaces
  # the params layer. Runs on every Ollama start, AFTER create-profiles (so a
  # plain `ollama create` can never overwrite a clone afterwards), and VERIFIES
  # the result: clone model digest != base digest, blob on disk at exactly
  # base-size+marker, exactly one params layer. A silent skip here previously
  # left the cpu/gpu lanes sharing one runner — every lane switch then
  # reloaded the model and discarded the prompt cache — so verification
  # failure now fails the unit loudly instead of skipping.
  systemd.services.ollama-clone-profiles = lib.mkIf (cloneProfiles != { }) {
    description = "Import byte-different clones of LINDA Ollama models";
    after = [ "ollama.service" "ollama-create-profiles.service" ];
    wants = [ "ollama-create-profiles.service" ];
    requires = [ "ollama.service" ];
    partOf = [ "ollama.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      User = "ollama";
      Group = "ollama";
    };
    environment = { HOME = "/var/lib/ollama"; };
    script = ''
      set -uo pipefail
      store="/speed-storage/ollama"
      manifests="$store/manifests/registry.ollama.ai/library"
      blobs="$store/blobs"
      cp=${lib.getExe' pkgs_llm.coreutils "cp"}
      mv=${lib.getExe' pkgs_llm.coreutils "mv"}
      mkdir=${lib.getExe' pkgs_llm.coreutils "mkdir"}
      dirname=${lib.getExe' pkgs_llm.coreutils "dirname"}
      sha256sum=${lib.getExe' pkgs_llm.coreutils "sha256sum"}
      cut=${lib.getExe' pkgs_llm.coreutils "cut"}
      stat=${lib.getExe' pkgs_llm.coreutils "stat"}
      wc=${lib.getExe' pkgs_llm.coreutils "wc"}
      jq=${lib.getExe pkgs_llm.jq}
      # Model-layer digest selector: manifest mediaType first, largest-layer
      # fallback (robust to manifest-format drift). Empty result is an error
      # below, never a silent skip.
      modelfilter='([.layers[] | select(.mediaType == "application/vnd.ollama.image.model")][0].digest) // (.layers | max_by(.size) | .digest) // empty'
      failed=0
      ${lib.concatStrings (lib.mapAttrsToList
        (name: p:
          let
            b = splitTag p.base;
            c = splitTag p.tag;
          in
          ''
            clone="$manifests/${c.name}/${c.tag}"
            base="$manifests/${b.name}/${b.tag}"
            if [ ! -e "$base" ]; then
              echo "skipped: ${p.tag} (base ${p.base} not local)" >&2
              failed=$((failed + 1))
            else
              digest=$($jq -r "$modelfilter" "$base" 2>/dev/null || true)
              cur=""
              if [ -e "$clone" ]; then
                cur=$($jq -r "$modelfilter" "$clone" 2>/dev/null || true)
              fi
              # Rebuild unless the clone is verifiably byte-different: tag
              # present, both digests readable, digests differ, blob on disk.
              rebuild=0
              if [ ! -e "$clone" ]; then
                rebuild=1
              elif [ -z "$digest" ]; then
                echo "error: cannot read base model digest for ${p.tag} ($base)" >&2
                failed=$((failed + 1))
                rebuild=-1
              elif [ -z "$cur" ] || [ "$cur" = "$digest" ] || [ ! -e "$blobs/''${cur/sha256:/sha256-}" ]; then
                rebuild=1
              fi
              if [ "$rebuild" = 1 ]; then
                if [ -z "$digest" ]; then
                  echo "error: cannot clone ${p.tag}: base digest unknown" >&2
                  failed=$((failed + 1))
                else
                  src="$blobs/''${digest/sha256:/sha256-}"
                  tmp="$blobs/.clone-${c.name}-$$"
                  $cp "$src" "$tmp"
                  printf 'LINDA-CLONE-${c.name}' >> "$tmp"
                  hex=$($sha256sum "$tmp" | $cut -d' ' -f1)
                  size=$($stat -c %s "$tmp")
                  $mv "$tmp" "$blobs/sha256-$hex"
                  params="$blobs/.params-${c.name}-$$"
                  printf '%s' '${cloneParams p}' > "$params"
                  phex=$($sha256sum "$params" | $cut -d' ' -f1)
                  psize=$($stat -c %s "$params")
                  $mv "$params" "$blobs/sha256-$phex"
                  $mkdir -p "$($dirname "$clone")"
                  $jq --arg md "sha256:$hex" --arg bd "$digest" --argjson ms "$size" \
                    --arg pd "sha256:$phex" --argjson ps "$psize" '
                    .layers = ([.layers[]
                      | select(.mediaType != "application/vnd.ollama.image.params")
                      | if .digest == $bd then .digest = $md | .size = $ms else . end]
                      + [{ mediaType: "application/vnd.ollama.image.params", digest: $pd, size: $ps }])
                  ' "$base" > "$clone.tmp"
                  $mv "$clone.tmp" "$clone"
                  # Verify the written manifest really is byte-different:
                  # digest changed, blob present at base+marker size, and
                  # exactly one params layer survived the rewrite.
                  cur2=$($jq -r "$modelfilter" "$clone" 2>/dev/null || true)
                  paramscount=$($jq '[.layers[] | select(.mediaType == "application/vnd.ollama.image.params")] | length' "$clone" 2>/dev/null || true)
                  verify_ok=1
                  if [ -z "$cur2" ] || [ "$cur2" = "$digest" ]; then verify_ok=0; fi
                  cloneblob="$blobs/''${cur2/sha256:/sha256-}"
                  if [ ! -e "$cloneblob" ]; then verify_ok=0; fi
                  if [ "$verify_ok" = 1 ]; then
                    markerlen=$(printf 'LINDA-CLONE-${c.name}' | $wc -c)
                    basesize=$($stat -c %s "$src")
                    clonesize=$($stat -c %s "$cloneblob")
                    if [ "$clonesize" != "$((basesize + markerlen))" ]; then verify_ok=0; fi
                  fi
                  if [ "$paramscount" != "1" ]; then verify_ok=0; fi
                  if [ "$verify_ok" = 0 ]; then
                    echo "error: clone verification failed for ${p.tag} (clone=$cur2 base=$digest params_layers=$paramscount)" >&2
                    failed=$((failed + 1))
                  else
                    echo "cloned+verified: ${p.tag} blob=$cur2"
                  fi
                fi
              elif [ "$rebuild" = 0 ]; then
                echo "clone ok (byte-different): ${p.tag} blob=$cur"
              fi
            fi
          '')
        cloneProfiles)}
      [ "$failed" -eq 0 ] || exit 1
    '';
  };

  # Hot models are pinned with keep_alive = -1 for as long as the Ollama
  # service runs; a pin does not prevent eviction under
  # OLLAMA_MAX_LOADED_MODELS pressure (the scheduler ignores expiry).
  systemd.services.ollama-hot-models = lib.mkIf (hotTags != [ ]) {
    description = "Pin hot LINDA Ollama models in memory";
    after = [ "ollama.service" "ollama-clone-profiles.service" ];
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
