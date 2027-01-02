# LINDA's Ollama daemons: one unit set per entry in linda-ollama-daemons.nix.
#
#   ollama-cpu     boot; the only daemon with hot (pinned) models
#   ollama-cuda    boot; loads on demand, unloads when idle
#   ollama-vulkan  experimental; manual start, conflicts with ollama-cuda
#
# Each daemon has its own scheduler, so the same model can be resident on CPU
# and GPU at once. The nixpkgs services.ollama module is single-instance and is
# not used here.
{ config
, lib
, pkgs_llm
, pkgsCuda
, ...
}:
let
  # Tags, context geometry and ports are shared with the LiteLLM catalogue
  # (services/litellm-backends.nix) so routes and created tags cannot skew.
  profiles = import ./linda-ollama-models.nix;
  ports = import ./linda-ollama-daemons.nix;

  address = "10.88.127.88"; # WireGuard plane only — not loopback, not all interfaces
  catalogueStore = "/speed-storage/ollama";

  daemons = lib.mapAttrs
    (name: d: d // rec {
      unit = "ollama-${name}";
      url = "http://${address}:${toString d.port}";
      stateSource = "/speed-storage/var-lib-${unit}";
      stateDir = "/var/lib/${unit}";
      profiles = lib.filterAttrs (_: p: p.daemon == name) allProfiles;
    } // settings.${name})
    ports;
  allProfiles = profiles;

  # MemoryMax of cpu + cuda stays below LINDA's 125 GiB. Vulkan never runs
  # alongside CUDA.
  settings = {
    cpu = {
      package = pkgs_llm.ollama-cpu;
      modelsDir = catalogueStore;
      autoStart = true;
      gpu = false;
      maxLoaded = 2;
      memoryHigh = "40G";
      memoryMax = "48G";
      environment = { };
    };
    cuda = {
      package = pkgsCuda.ollama-cuda;
      modelsDir = "/var/lib/ollama-cuda/models";
      autoStart = true;
      gpu = true;
      maxLoaded = 1;
      memoryHigh = "52G";
      memoryMax = "60G";
      environment = { };
    };
    vulkan = {
      package = pkgs_llm.ollama-vulkan;
      modelsDir = "/var/lib/ollama-vulkan/models";
      autoStart = false;
      gpu = true;
      maxLoaded = 1;
      memoryHigh = "24G";
      memoryMax = "32G";
      # nixpkgs only wraps the CUDA and ROCm builds, so the Vulkan loader has
      # to be supplied here.
      environment = {
        OLLAMA_VULKAN = "1";
        LD_LIBRARY_PATH = "${lib.getLib pkgs_llm.vulkan-loader}/lib:/run/opengl-driver/lib";
      };
    };
  };

  gpuDaemons = lib.filterAttrs (_: d: d.gpu) daemons;
  hotProfiles = lib.filter (p: p.hot or false) (lib.attrValues profiles);
  hotTags = map (p: p.tag) hotProfiles;
  basesOf = d: lib.unique (map (p: p.base) (lib.attrValues d.profiles));

  # Ollama option names for the catalogue sampling keys.
  samplingNames = {
    temperature = "temperature";
    topP = "top_p";
    topK = "top_k";
    minP = "min_p";
    presencePenalty = "presence_penalty";
    repeatPenalty = "repeat_penalty";
  };

  # Locally built GGUF base models. ollama create calls os.Chtimes on existing
  # layer blobs, which requires the target to be owned by the unprivileged
  # ollama user and reachable under the CPU daemon's writable modelsDir.
  # ollama-local-models hardlinks the canonical source into
  # /speed-storage/ollama/local, imports the base tag if missing, and replaces
  # the content-addressed blob with a symlink to that hardlink. The source
  # inode is chowned to ollama by ollama-local-models-ownership, so no manual
  # sudo chown is needed. These names are excluded from the model loader
  # because they are not registry-pullable.
  #
  # The list is derived from the profile catalogue: a profile that declares
  # `gguf` owns its base tag. Do not add a second hand list here.
  localBaseGgufs = lib.foldl'
    (acc: p:
      if builtins.hasAttr p.base acc then
        if acc.${p.base} == p.gguf then acc
        else throw "linda-ollama-models.nix: conflicting gguf for base ${p.base}"
      else acc // { ${p.base} = p.gguf; })
    { }
    (lib.filter (p: p ? gguf) (lib.attrValues profiles));
  localBaseModels = lib.mapAttrsToList
    (base: gguf: {
      name = base;
      source = gguf.source;
      path = gguf.path or "${catalogueStore}/local/${baseNameOf gguf.source}";
      inherit (gguf) sha256;
    })
    localBaseGgufs;

  localBaseTags = map (m: m.name) localBaseModels;
  pullableBases = lib.subtractLists localBaseTags
    (lib.unique (map (p: p.base) (lib.attrValues profiles)));

  localBaseModelfiles = lib.listToAttrs (map
    (m: lib.nameValuePair m.name
      (pkgs_llm.writeText "${m.name}.Modelfile" "FROM ${m.path}\n"))
    localBaseModels);

  # num_ctx is the whole budget (input + output); num_thread is llama.cpp -t.
  modelfileText = p: ''
    FROM ${p.base}
    PARAMETER num_ctx ${toString p.numCtx}
    PARAMETER num_thread ${toString p.numThread}
    PARAMETER num_gpu ${toString p.numGpu}
    ${lib.concatStrings (lib.mapAttrsToList
      (k: v: "PARAMETER ${samplingNames.${k}} ${toString v}\n")
      (p.sampling or { }))}
  '';

  curl = lib.getExe pkgs_llm.curl;
  sleep = lib.getExe' pkgs_llm.coreutils "sleep";

  waitReady = d: ''
    tries=0
    until ${curl} -sf -m 2 "${d.url}/api/version" >/dev/null; do
      tries=$((tries + 1))
      if [ "$tries" -ge 60 ]; then
        echo "${d.unit} did not become ready" >&2
        exit 1
      fi
      ${sleep} 1
    done
  '';

  # ollama-seed-store SOURCE_STORE TARGET_STORE MODEL[:TAG]...
  #
  # Hardlinks base models from one store into another. Each daemon prunes blobs
  # its own manifests do not reference, so stores are never shared; a prune only
  # drops that store's link. Both stores must be on the same filesystem.
  seedStore =
    let
      cat = lib.getExe' pkgs_llm.coreutils "cat";
      dirname = lib.getExe' pkgs_llm.coreutils "dirname";
      jq = lib.getExe pkgs_llm.jq;
      ln = lib.getExe' pkgs_llm.coreutils "ln";
      mkdir = lib.getExe' pkgs_llm.coreutils "mkdir";
      mv = lib.getExe' pkgs_llm.coreutils "mv";
      rm = lib.getExe' pkgs_llm.coreutils "rm";
    in
    pkgs_llm.writeShellApplication {
      name = "ollama-seed-store";
      runtimeInputs = [ pkgs_llm.coreutils pkgs_llm.jq ];
      text = ''
        if [ "$#" -lt 2 ]; then
          echo "usage: ollama-seed-store SOURCE_STORE TARGET_STORE MODEL[:TAG]..." >&2
          exit 2
        fi

        src="$1"
        dst="$2"
        shift 2
        failed=0

        ${mkdir} -p "$dst/blobs" "$dst/manifests"

        # Ollama reads manifests-v2 first and falls back to the legacy tree.
        find_manifest() {
          local rel="$1" candidate
          for candidate in \
            "$src/manifests-v2/ollama.com/library/$rel" \
            "$src/manifests/registry.ollama.ai/library/$rel" \
            "$src/manifests/ollama.com/library/$rel"; do
            if [ -e "$candidate" ]; then
              printf '%s\n' "$candidate"
              return 0
            fi
          done
          return 1
        }

        link_blob() {
          local file="''${1/sha256:/sha256-}"
          if [ ! -e "$src/blobs/$file" ]; then
            return 1
          fi
          if [ ! "$dst/blobs/$file" -ef "$src/blobs/$file" ]; then
            # -L: local GGUF blobs are symlinks to the staged file; link the file.
            ${ln} -L -f "$src/blobs/$file" "$dst/blobs/$file"
          fi
        }

        seed_manifest() {
          local manifest="$1" digest digests children resolved=0
          digests="$(${jq} -r '[.config.digest?, .layers[]?.digest] | map(select(. != null and . != "")) | .[]' "$manifest")" || return 1
          children="$(${jq} -r '.manifests[]?.digest' "$manifest")" || return 1
          if [ -z "$digests$children" ]; then
            echo "error: no blobs referenced by $manifest" >&2
            return 1
          fi
          for digest in $digests; do
            if ! link_blob "$digest"; then
              echo "error: blob $digest missing from $src" >&2
              return 1
            fi
          done
          # A manifest list may name variants that were never pulled; one must exist.
          for digest in $children; do
            if link_blob "$digest"; then
              seed_manifest "$src/blobs/''${digest/sha256:/sha256-}" || return 1
              resolved=1
            fi
          done
          if [ -n "$children" ] && [ "$resolved" -eq 0 ]; then
            echo "error: no local variant for $manifest" >&2
            return 1
          fi
        }

        for model in "$@"; do
          name="''${model%%:*}"
          tag="latest"
          if [ "$name" != "$model" ]; then
            tag="''${model#*:}"
          fi
          if ! manifest="$(find_manifest "$name/$tag")"; then
            echo "skipped: $model (not in $src)" >&2
            failed=$((failed + 1))
            continue
          fi
          if ! seed_manifest "$manifest"; then
            failed=$((failed + 1))
            continue
          fi
          target="$dst/manifests/registry.ollama.ai/library/$name/$tag"
          ${mkdir} -p "$(${dirname} "$target")"
          ${cat} "$manifest" > "$target.tmp"
          ${mv} -f "$target.tmp" "$target"
          # A stale v2 entry would shadow the manifest just written.
          ${rm} -f "$dst/manifests-v2/ollama.com/library/$name/$tag"
          echo "seeded: $model"
        done

        [ "$failed" -eq 0 ]
      '';
    };

  asOllama = {
    User = "ollama";
    Group = "ollama";
  };

  daemonUnit = name: d: {
    description = "Ollama (${name})";
    wantedBy = lib.optional d.autoStart "multi-user.target";
    after = [ "network.target" ];
    conflicts = lib.optional (name == "vulkan") "ollama-cuda.service";
    unitConfig.RequiresMountsFor = [ d.stateDir ];
    environment = {
      HOME = d.stateDir;
      OLLAMA_HOST = "${address}:${toString d.port}";
      OLLAMA_MODELS = d.modelsDir;
      OLLAMA_MAX_LOADED_MODELS = toString d.maxLoaded;
      OLLAMA_NUM_PARALLEL = "1";
      OLLAMA_KEEP_ALIVE = "1h"; # Unload after 1 hour idle — fleetwide standard
      OLLAMA_LOAD_TIMEOUT = "20m"; # Allow large models to load without connection drop
      # Daemon-wide KV quantisation (llama.cpp --cache-type-k/v). Halves KV
      # for every model; required for 128K full-offload on the 12 GiB GPU.
      OLLAMA_KV_CACHE_TYPE = "q8_0";
    } // d.environment;
    # Hardening mirrors the nixpkgs services.ollama unit.
    serviceConfig = asOllama // {
      Type = "exec";
      ExecStart = "${lib.getExe d.package} serve";
      Restart = "on-failure";
      RestartSec = 5;
      WorkingDirectory = d.stateDir;
      ReadWritePaths = lib.unique [ d.stateDir ]
        ++ lib.optional (!d.gpu) d.modelsDir;
      MemoryHigh = d.memoryHigh;
      MemoryMax = d.memoryMax;
      CapabilityBoundingSet = [ "" ];
      DevicePolicy = "closed";
      LockPersonality = true;
      MemoryDenyWriteExecute = true;
      NoNewPrivileges = true;
      PrivateDevices = !d.gpu;
      PrivateTmp = true;
      PrivateUsers = true;
      ProcSubset = "all"; # /proc/meminfo
      ProtectClock = true;
      ProtectControlGroups = true;
      ProtectHome = true;
      ProtectHostname = true;
      ProtectKernelLogs = true;
      ProtectKernelModules = true;
      ProtectKernelTunables = true;
      ProtectProc = "invisible";
      ProtectSystem = "strict";
      RemoveIPC = true;
      RestrictAddressFamilies = [ "AF_INET" "AF_INET6" "AF_UNIX" ];
      RestrictNamespaces = true;
      RestrictRealtime = true;
      RestrictSUIDSGID = true;
      SystemCallArchitectures = "native";
      SystemCallFilter = [ "@system-service @resources" "~@privileged" ];
      UMask = "0077";
    } // lib.optionalAttrs d.gpu {
      DeviceAllow = [
        "char-nvidiactl"
        "char-nvidia-caps"
        "char-nvidia-frontend"
        "char-nvidia-uvm"
        "char-drm"
      ];
      SupplementaryGroups = [ "render" ];
    };
  };

  # Hardlinks the daemon's base models out of the CPU catalogue before it
  # starts. Not RemainAfterExit, so it re-runs on every daemon start.
  seedUnit = d: {
    description = "Seed the ${d.unit} model store";
    wantedBy = [ "${d.unit}.service" ];
    before = [ "${d.unit}.service" ];
    wants = [ "ollama-local-models.service" ];
    after = [ "ollama-local-models.service" ];
    unitConfig.RequiresMountsFor = [ d.stateDir ];
    serviceConfig = asOllama // {
      Type = "oneshot";
      UMask = "0077";
      # Written through /speed-storage, not the bind mount: hardlinks cannot
      # cross mount points.
      ExecStart = lib.escapeShellArgs ([
        (lib.getExe seedStore)
        catalogueStore
        "${d.stateSource}/models"
      ] ++ basesOf d);
    };
  };

  # Creates the daemon's tags over bases already in its store. Never pulls: a
  # missing base is reported and skipped. Pulls stay with ollama-model-loader.
  profilesUnit = d:
    let source = if d.gpu then "${d.unit}-seed.service" else "ollama-local-models.service";
    in {
      description = "Create ${d.unit} model tags";
      wantedBy = [ "${d.unit}.service" ];
      requires = [ "${d.unit}.service" ];
      partOf = [ "${d.unit}.service" ];
      wants = [ source ];
      after = [ "${d.unit}.service" source ];
      environment = {
        HOME = d.stateDir;
        OLLAMA_HOST = d.url;
      };
      serviceConfig = asOllama // {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        set -uo pipefail
        ollama=${lib.getExe d.package}
        failed=0
        ${waitReady d}
        ${lib.concatStrings (lib.mapAttrsToList
          (_: p: ''
            if ! "$ollama" show ${lib.escapeShellArg p.base} >/dev/null 2>&1; then
              echo "skipped: ${p.tag} (base ${p.base} not local; run ollama-model-loader first)" >&2
              failed=$((failed + 1))
            elif ! "$ollama" create ${lib.escapeShellArg p.tag} -f /etc/ollama/modelfiles/${p.tag}; then
              echo "not created: ${p.tag}" >&2
              failed=$((failed + 1))
            fi
          '')
          d.profiles)}
        [ "$failed" -eq 0 ] || exit 1
      '';
      restartTriggers = map modelfileText (lib.attrValues d.profiles);
    };
in
{
  assertions = [
    {
      assertion = lib.all (p: ports ? ${p.daemon}) (lib.attrValues profiles);
      message = "linda-ollama-models.nix: every profile must name a daemon from linda-ollama-daemons.nix.";
    }
    {
      assertion = lib.all (p: p.daemon == "cpu") hotProfiles;
      message = "linda-ollama-models.nix: only CPU profiles may be hot.";
    }
    {
      assertion = lib.all
        (d: lib.elem d.port config.networking.firewall.interfaces.wireg0.allowedTCPPorts)
        (lib.attrValues daemons);
      message = "topology/LINDA.json: wireg0 must open every port in linda-ollama-daemons.nix.";
    }
  ];

  # Fixed at the ID systemd's DynamicUser gave this name, which already owns
  # the store. /var/lib/nixos is on tmpfs, so an auto-allocated ID could change
  # between boots.
  users.users.ollama = {
    isSystemUser = true;
    uid = 61547;
    group = "ollama";
    home = "/var/lib/ollama-cpu";
  };
  users.groups.ollama.gid = 61547;

  # State lives on /speed-storage because the root filesystem is tmpfs.
  systemd.tmpfiles.rules = [
    "d ${catalogueStore} 0755 ollama ollama -"
  ] ++ map (d: "d ${d.stateSource} 0750 ollama ollama -") (lib.attrValues daemons);

  # zfs-mount and the assertion matter: a bind made before the pool is mounted
  # silently captures an empty tmpfs directory. DefaultDependencies is off
  # because it orders mounts before local-fs.target, which tmpfiles waits for:
  # systemd would break that cycle by dropping the mount.
  systemd.mounts = map
    (d: {
      where = d.stateDir;
      what = d.stateSource;
      options = "bind";
      wantedBy = [ "multi-user.target" ];
      after = [
        "zfs-mount.service"
        "systemd-tmpfiles-setup.service"
        "systemd-tmpfiles-resetup.service"
      ];
      before = [ "umount.target" ];
      conflicts = [ "umount.target" ];
      unitConfig = {
        DefaultDependencies = false;
        AssertPathIsMountPoint = "/speed-storage";
      };
    })
    (lib.attrValues daemons);

  environment.etc = lib.mapAttrs'
    (_: p: lib.nameValuePair "ollama/modelfiles/${p.tag}" { text = modelfileText p; })
    profiles;

  systemd.services =
    lib.mapAttrs' (name: d: lib.nameValuePair d.unit (daemonUnit name d)) daemons
    // lib.mapAttrs' (_: d: lib.nameValuePair "${d.unit}-seed" (seedUnit d)) gpuDaemons
    // lib.mapAttrs' (_: d: lib.nameValuePair "${d.unit}-profiles" (profilesUnit d)) daemons
    // {
      # Import local GGUF base tags into the CPU catalogue and point their
      # content-addressed blobs at the staged files. Cheap on repeat boots.
      ollama-local-models = {
        description = "Import local GGUF base tags into the LINDA Ollama catalogue";
        wantedBy = [ "ollama-cpu.service" ];
        requires = [ "ollama-cpu.service" ];
        partOf = [ "ollama-cpu.service" ];
        after = [ "ollama-cpu.service" ];
        environment = {
          HOME = daemons.cpu.stateDir;
          OLLAMA_HOST = daemons.cpu.url;
        };
        serviceConfig = asOllama // {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          set -euo pipefail
          blobs="${catalogueStore}/blobs"
          ollama=${lib.getExe daemons.cpu.package}
          ln=${lib.getExe' pkgs_llm.coreutils "ln"}
          mkdir=${lib.getExe' pkgs_llm.coreutils "mkdir"}
          rm=${lib.getExe' pkgs_llm.coreutils "rm"}
          readlink=${lib.getExe' pkgs_llm.coreutils "readlink"}
          $mkdir -p "${catalogueStore}/local"
          ${waitReady daemons.cpu}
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
                $ollama create "$tag" -f ${localBaseModelfiles.${m.name}}
              fi
              if [ ! -L "$blob" ] || [ "$($readlink "$blob")" != "$gguf" ]; then
                $rm -f "$blob"
                $ln -s "$gguf" "$blob"
              fi
            fi
          '') localBaseModels)}
        '';
      };

      # Hands the local GGUF sources to the ollama user before import.
      # ollama create chtimes the hardlinked blob, so the inode must be owned
      # by ollama; this replaces the manual `sudo chown ollama:users <gguf>`.
      ollama-local-models-ownership = {
        description = "Give local GGUF sources ollama ownership";
        wantedBy = [ "ollama-local-models.service" ];
        partOf = [ "ollama-local-models.service" ];
        before = [ "ollama-local-models.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          set -euo pipefail
          chown=${lib.getExe' pkgs_llm.coreutils "chown"}
          chmod=${lib.getExe' pkgs_llm.coreutils "chmod"}
          ${lib.concatStrings (map (m: ''
            if [ -f ${lib.escapeShellArg m.source} ]; then
              $chown ollama:users ${lib.escapeShellArg m.source}
              $chmod 660 ${lib.escapeShellArg m.source}
            fi
          '') localBaseModels)}
        '';
      };

      # Pins hot models (keep_alive = -1) for as long as the CPU daemon runs.
      ollama-cpu-hot = {
        description = "Pin hot models in ollama-cpu";
        wantedBy = [ "ollama-cpu.service" ];
        requires = [ "ollama-cpu.service" ];
        partOf = [ "ollama-cpu.service" ];
        wants = [ "ollama-cpu-profiles.service" ];
        after = [ "ollama-cpu.service" "ollama-cpu-profiles.service" ];
        serviceConfig = asOllama // {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          set -uo pipefail
          failed=0
          for tag in ${lib.escapeShellArgs hotTags}; do
            if ! ${curl} -sSf -m 600 -X POST "${daemons.cpu.url}/api/generate" \
              -H 'Content-Type: application/json' \
              -d "{\"model\":\"$tag\",\"keep_alive\":-1}" >/dev/null; then
              echo "could not pin $tag" >&2
              failed=$((failed + 1))
            fi
          done
          [ "$failed" -eq 0 ] || exit 1
        '';
      };

      # Manual start: operators explicitly pull models into the catalogue, then
      # restart ollama-cuda to seed them.
      ollama-model-loader = {
        description = "Pull LINDA base models into the Ollama catalogue";
        requires = [ "ollama-cpu.service" ];
        after = [ "ollama-cpu.service" "network-online.target" ];
        wants = [ "network-online.target" ];
        environment = {
          HOME = daemons.cpu.stateDir;
          OLLAMA_HOST = daemons.cpu.url;
        };
        serviceConfig = asOllama // { Type = "exec"; };
        script = ''
          set -euo pipefail
          ${waitReady daemons.cpu}
          for model in ${lib.escapeShellArgs pullableBases}; do
            ${lib.getExe daemons.cpu.package} pull "$model"
          done
        '';
      };
    };
}
