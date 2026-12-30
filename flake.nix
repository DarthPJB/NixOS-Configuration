{
  description = "A NixOS flake for John Bargman's machine provisioning";

  nixConfig = {
    extra-substituters = [
      "https://cache.johnbargman.net"
      "https://install.determinate.systems"
    ];
    extra-trusted-public-keys = [
      "cache.johnbargman.net:A4GtVLF/JKtEcHHcT/4rBPvjg1b+xIH1AaHvxhSzUSk="
      "cache.flakehub.com-3:hJuILl5sVK4iKm86JzgdXW12Y2Hwd5G07qKtHTOcDCM="
      "install.determinate.systems:a7GMGXFqz7lFjOE45sTRq1g/RX6KFHRKHXOHTi1uFhM="
    ];
  };

  inputs = {
    carmelsite.url = "git+https://gitlab.com/mecha-team-zero/carmelsite.git";
    deadnix.url = "https://flakehub.com/f/astro/deadnix/1";
    nix-src.url = "github:darthpjb/nix-src/fix/ssh-master-localcommand-protocol-leak";
    determinate = {
      url = "https://flakehub.com/f/DeterminateSystems/determinate/3";
      inputs.nix.follows = "nix-src";
    };
    # operation = { url = "git+ssh://git@operation.staging.platonic.systems:2222/dog_food/operation-studio.git"; };
    disko = { url = "https://flakehub.com/f/nix-community/disko/1"; inputs.nixpkgs.follows = "nixpkgs_stable"; };
    secrix.url = "github:Platonic-Systems/secrix";
    nixinate = { url = "github:Bargman-Tech/nixinate"; inputs.nixpkgs.follows = "nixpkgs_stable"; };
    nixpkgs_stable.url = "https://flakehub.com/f/NixOS/nixpkgs/0";
    nixpkgs_unstable.url = "https://flakehub.com/f/DeterminateSystems/nixpkgs-weekly/0";
    nixpkgs_llm.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    llm-flake.url = "github:numtide/llm-agents.nix";
    parsecgaming.url = "github:DarthPJB/parsec-gaming-nix";
    nixos-hardware.url = "github:nixos/nixos-hardware";
    hype-train-claw.url = "github:marijanp/zeroclaw";
    hype-train-outlaw.url = "git+https://gitlab.com/mecha-team-zero/macha-orchestration";
    star-citizen.url = "github:LovingMelody/nix-citizen";
    xlibre-overlay.url = "git+https://codeberg.org/takagemacoed/xlibre-overlay";
    ratty.url = "github:DarthPJB/ratty";
    ikbaeb-th = { url = "github:DarthPJB/IKBAEB-th"; };
    bargman-assets.url = "git+https://gitlab.com/mecha-team-zero/bargman-assets.git";
    denton-glasses.url = "git+https://gitlab.com/mecha-team-zero/denton-glasses.git";
    personal-site = { url = "git+https://gitlab.com/mecha-team-zero/bargman-website.git"; };
    # HEARTBEAT TEST OVERRIDE — the url points at the local worktree
    # /tmp/opencode2/llm-core-heartbeat (branch feat/heartbeat-flow) so the
    # heartbeat harness can be built and evaluated before it is pushed.
    # Restore `url = "gitlab:mecha-team-zero/llm-core"` to return to the
    # published llm-core, and drop the path lock entry.
    LLM-CORE = { url = "path:/tmp/opencode2/llm-core-heartbeat"; inputs.nixpkgs.follows = "nixpkgs_llm"; inputs.nix-mcp-servers.inputs.nixpkgs.follows = "nixpkgs_stable"; };
    # Uses git+https for netrc token authentication. The configuration is owned
    malayalam.url = "git+https://gitlab.com/mecha-team-zero/Malayalam.git";
    assimilator-probe.url = "git+https://gitlab.com/mecha-team-zero/assimilator-probe.git";
    gamingHost1.url = "git+https://gitlab.com/mecha-team-zero/gaming-host-1.git";
    # Shared configuration surface — topology engine (mktopology, mkRegistry,
    mayo.url = "git+https://github.com/Bargman-Tech/mayo.git";
    # GitHub Actions CI engine (secret-sauce plan R1) — mkCi + workflow apps,
    nix-github-ci = {
      url = "github:Bargman-Tech/nix-github-ci";
      inputs.nixpkgs.follows = "nixpkgs_stable";
    };
  };
  outputs = { self, deadnix, determinate, disko, nixinate, nixos-hardware, nixpkgs_stable, nixpkgs_unstable, nixpkgs_llm, llm-flake, hype-train-outlaw, star-citizen, parsecgaming, secrix, hype-train-claw, carmelsite, xlibre-overlay, ratty, ikbaeb-th, bargman-assets, denton-glasses, personal-site, LLM-CORE, malayalam, nix-src, assimilator-probe, gamingHost1, mayo, nix-github-ci }:
    let
      nixpkgs = nixpkgs_stable.legacyPackages.x86_64-linux;
      lib = nixpkgs_stable.lib;
      # Mayo library layers (Step 3b): Ketchup = topology + host management,
      # Mayo = system configuration helpers + other library assets. This repo
      # vendors no library files (LDR-001 D-10).
      ketchup = import "${mayo.lib}/ketchup/topology_library.nix" {
        inherit lib;
        topologyDir = ./topology;
        pubKeyDir = ./secrets/public_keys/wireguard;
      };
      mayoLib = import "${mayo.lib}/mayo/mayo_library.nix";
      goldenApps = import mayoLib.golden.apps { inherit lib; pkgs = nixpkgs; };
      topoRegistry = ketchup.registry;
      # ── mayo-split Step 2: consume the child's `bargman-tech` schema ──
      # gaming-host-1's own topology + public identity come from the child
      # flake; the parent aggregates them with its own topology/*.json.
      gamingSchema = gamingHost1.bargman-tech;
      gamingTopology = gamingSchema.topology.json;
      gamingWgPub = gamingSchema.identity.wireguard;
      aggregatedHosts = topoRegistry.hosts // {
        ${gamingTopology.hostname} = gamingTopology;
      };
      aggregatedRegistry = topoRegistry // { hosts = aggregatedHosts; };
      # Topology-to-config: pure JSON → config attrsets (Ketchup API; the
      # registry override preserves the Step-2 fleet-aggregation form).
      topologyConfigs = ketchup.mktopology {
        registry = aggregatedRegistry;
        wireguardPubKeys = { ${gamingTopology.hostname} = gamingWgPub; };
      };
      # Host management (Ketchup): coordToIp feeds topoIp; deriveTopo feeds
      # mkKnownHosts below.
      coordToIp = ketchup.coordToIp;
      # Backward-compatible topo attrset derived from JSON registry
      topo = ketchup.deriveTopo aggregatedHosts;
      # Get wireguard IP for a machine from topology registry
      topoIp = machineName:
        let
          host = aggregatedHosts.${machineName} or null;
          wgCoords =
            if host != null then
              builtins.filter (c: c.plane_name == "wg") (host.coordinate or [ ])
            else [ ];
          wgCoord = if wgCoords != [ ] then builtins.head wgCoords else null;
        in
        if wgCoord != null then
          coordToIp wgCoord
        else throw "topoIp: ${machineName} has no WG coordinate in topology JSON";
      # LLM nixpkgs instance — imported WITHOUT global cudaSupport so torch and
      # every other package stay CPU-only.
      pkgs_llm = import nixpkgs_llm {
        system = "x86_64-linux";
        config.allowUnfree = true;
        config.problems.handlers = {
          # CUDA vLLM and its CUDA-only deps are marked broken upstream; warn
          # instead of failing so the scoped pkgsCuda.vllm override can build.
          vllm.broken = "warn";
          flashinfer-python.broken = "warn";
          tokenspeed-mla.broken = "warn";
        };
      };
      # Separate nixpkgs import with cudaSupport = true — used ONLY for vllm.
      # This avoids overlays entirely: two clean imports, each with its own config.
      pkgsCuda = import nixpkgs_llm {
        system = "x86_64-linux";
        config.allowUnfree = true;
        config.cudaSupport = true;
        config.cudnnSupport = true;
        config.problems.handlers = {
          vllm.broken = "warn";
          flashinfer-python.broken = "warn";
          tokenspeed-mla.broken = "warn";
        };
      };
      # AMD ZenDNN plugin — wheel, not a source build. Used by CPU vLLM.
      zentorch = pkgs_llm.python313Packages.callPackage ./pkgs/zentorch { };
      # CPU vLLM wrapper: +cpu importlib.metadata version + zentorch on PYTHONPATH.
      # Does not rebuild vLLM.
      pkgsCpuVllm = pkgs_llm.callPackage ./pkgs/vllm-cpu {
        vllm = pkgs_llm.vllm;
        python3 = pkgs_llm.python313;
        inherit zentorch;
      };
      globalArgs = {
        inherit self;
        inherit ikbaeb-th;
        inherit bargman-assets;
        inherit denton-glasses;
        inherit personal-site;
        inherit LLM-CORE;
        inherit llm-flake;
        # inherit operation;
        inherit pkgs_llm;
        inherit pkgsCuda;
        inherit pkgsCpuVllm;
      };
      minecraft-curseforge-builder = nixpkgs.callPackage ./pkgs/minecraft-curseforge { };
      prometheus-mcp-server-builder = nixpkgs.callPackage ./pkgs/prometheus-mcp-server { };
      commonModules = [
        secrix.nixosModules.default
        ratty.nixosModules.default
        (mayoLib.rcloneTarget)
        ./configuration.nix
        ./modules/ssh-multiplex.nix
        # Skip nix test suite — OOMs on remote builders during source build.
        # The forked nix (darthpjb/nix-src) builds from source, not from cache.
        #
        # LINDA is excluded: services.theRunner hard-wires its own patched
        # nix (mkForce, so both definitions sit at the same priority and
        # conflict). On LINDA the runner's nix wins; everywhere else this
        # Determinate build stays.
        ({ pkgs, lib, hostname, ... }: lib.mkIf (hostname != "LINDA") {
          nix.package = lib.mkForce (determinate.inputs.nix.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs (_old: { doCheck = false; }));
        })
        {
          programs.ssh.knownHosts = mkKnownHosts self.nixosConfigurations;
          nixpkgs.config.allowUnfree = true;
          nixpkgs.overlays = [
            ratty.overlays.default
            (final: prev: {
              minecraft-curseforge = minecraft-curseforge-builder;
              prometheus-mcp-server = prometheus-mcp-server-builder;
              # minecraft-curseforge-atm10 = self.packages.x86_64-linux.minecraft-curseforge-atm10;
              # minecraft-curseforge-atm10-to-the-sky = self.packages.x86_64-linux.minecraft-curseforge-atm10-to-the-sky;
              minecraft-curseforge-all-the-mons = self.packages.x86_64-linux.minecraft-curseforge-all-the-mons;
              squaremap-neoforge = self.packages.x86_64-linux.squaremap-neoforge;
            })
          ];
          system.stateVersion = "25.11";
          secrix.defaultEncryptKeys.John88 = [
            (builtins.readFile ./secrets/public_keys/JOHN_BARGMAN_ED_25519.pub) # Four years ago matthew croughan said "why bother putting that there?" so... This is why.
          ];
        }
      ];
      mkX86_64 = hostname: { extraModules ? [ ], hostPubKey ? builtins.readFile ./secrets/public_keys/host_keys/${hostname}.pub, host ? null, sshUser ? "deploy", buildOn ? "local", dt ? true, sshPort ? 1108, images ? { }, debug ? false, nixpkgs ? nixpkgs_stable }:
        let
          topologyPath = ./topology/${hostname}.json;
          topologyData =
            if builtins.pathExists topologyPath
            then builtins.fromJSON (builtins.readFile topologyPath)
            else null;
          topologyConfig = topologyConfigs.${hostname} or { };
        in
        nixpkgs.lib.nixosSystem {
          specialArgs = { inherit topologyData; };
          modules = commonModules ++ extraModules ++ (if dt then [ determinate.nixosModules.default ] else [ ]) ++ [
            ./machines/${hostname}
            topologyConfig # Merge topology-generated config
            {
              boot.kernelPatches = lib.singleton {
                name = "disable-backdoor";
                patch = null;
                features.rust = false;
              };

              nixpkgs.hostPlatform = "x86_64-linux";
              nix.registry.nixpkgs.flake = nixpkgs;
              networking.hostName = hostname;
              secrix.hostPubKey = if hostPubKey != null then hostPubKey else null;
              _module.args = globalArgs // {
                inherit hostname;
                unstable = import nixpkgs_unstable { localSystem = "x86_64-linux"; config.allowUnfree = true; };
                # pkgs_llm / pkgsCuda inherited from globalArgs — no duplicate import
                nixinate = {
                  inherit host sshUser buildOn debug;
                  port = sshPort;
                  inherit images;
                };
              };
            }
          ];
        };
      mkAarch64 = hostname: { extraModules ? [ ], hostPubKey ? builtins.readFile ./secrets/public_keys/host_keys/${hostname}.pub, host ? null, sshUser ? "deploy", buildOn ? "local", dt ? true, hardware ? nixos-hardware.nixosModules.raspberry-pi-4 }:
        let
          topologyPath = ./topology/${hostname}.json;
          topologyData =
            if builtins.pathExists topologyPath
            then builtins.fromJSON (builtins.readFile topologyPath)
            else null;
          topologyConfig = topologyConfigs.${hostname} or { };
        in
        nixpkgs_stable.lib.nixosSystem {
          specialArgs = { inherit topologyData; };
          modules = [
            "${nixpkgs_stable}/nixos/modules/installer/sd-card/sd-image-aarch64.nix"
            "${nixpkgs_stable}/nixos/modules/profiles/minimal.nix"
            hardware
          ] ++ commonModules ++ extraModules ++ (if dt then [ determinate.nixosModules.default ] else [ ]) ++ [
            ./machines/${hostname}
            topologyConfig # Merge topology-generated config
            {
              nixpkgs.overlays = [
                (final: super: {
                  makeModulesClosure = x: super.makeModulesClosure (x // { allowMissing = true; });
                })
              ];
              nixpkgs.hostPlatform = "aarch64-linux";
              networking.hostName = hostname;
              secrix.hostPubKey = if hostPubKey != null then hostPubKey else null;
              documentation = { dev.enable = false; man.enable = false; info.enable = false; enable = false; };
              disabledModules = [
                "profiles/all-hardware.nix"
                "profiles/base.nix"
              ];
              _module.args = globalArgs // {
                inherit hostname;
                unstable = import nixpkgs_unstable { localSystem = "aarch64-linux"; config.allowUnfree = true; };
                nixinate = {
                  inherit host sshUser;
                  buildOn = "local";
                  port = 1108;
                };
              };
            }
          ];
        };
      mkUncompressedSdImage = config:
        (config.extendModules {
          modules = [{ sdImage.compressImage = false; }];
        }).config.system.build.sdImage;
      mkUncompressedSdImages = configs:
        nixpkgs_stable.lib.genAttrs
          (map (cfg: cfg.config.system.name) configs)
          (name: mkUncompressedSdImage (builtins.getAttr name self.nixosConfigurations));

      # Unified known-hosts (mayo library — Step 3 ruling (c)). The entry loop
      # and the hostNames derivation moved verbatim into mayo; this call site
      # keeps the parent's inputs: machine set (topo ∪ active ∪ dormant) and key
      # source (secrix config first, secrets/ file fallback).
      mkKnownHosts = nixosConfigs:
        let
          # Combine active and dormant configs for key lookup
          allConfigs = nixosConfigs // (self.dormantConfigurations or { });

          # Get public key: secrix first, file fallback second
          getPubKey = name:
            let
              fromConfig = allConfigs.${name}.config.secrix.hostPubKey or null;
              fromFile =
                let p = ./secrets/public_keys/host_keys/${name}.pub;
                in if builtins.pathExists p then builtins.readFile p else null;
            in
            if fromConfig != null then fromConfig else fromFile;

          # Union of all known machines: topology + active configs + dormant configs
          allMachines = lib.unique (
            builtins.attrNames topo
            ++ builtins.attrNames nixosConfigs
            ++ builtins.attrNames (self.dormantConfigurations or { })
          );
        in
        ketchup.mkKnownHosts {
          machines = allMachines;
          pubKeyOf = getPubKey;
          inherit topo;
        };

      # Parallelism control for CI build jobs
      # Only GitHub Actions-level max-parallel — machines use their own nix.conf
      ciParallelism = {
        default = {
          max-parallel = 10;
        };
        perSystem = {
          aarch64-linux = {
            max-parallel = 2;
          };
        };
      };

      # CI/CD Configuration — nix-github-ci's mkCi derives machine lists from
      # self at eval time; all fleet data (exclusions, profiler target,
      # x86 timeout, IP-scan excludes) is passed here — Secret-Sauce (R1).
      ci = nix-github-ci.lib.mkCi {
        inherit self lib;
        pkgs = nixpkgs;
        parallelism = ciParallelism;
        fleet = {
          exclusions = [
            "cluster-box" # Malayalam passthrough — DO NOT build in CI (see flake.nix comment)
            "bargman-greeter-vm" # Test VM — not a deployment target
          ];
          profileTarget = "remote-builder"; # eval-profiler diagnostic step
          x86TimeoutMinutes = 720; # 12h — LINDA cold-cache builds take ~6h
          ipScanExcludes = [ "10.88.127" ]; # fleet VPN range (scan allowlist)
        };
      };
    in
    {
      inherit topologyConfigs;
      formatter."x86_64-linux" = nixpkgs.nixpkgs-fmt;
      apps."x86_64-linux" = { secrix = secrix.secrix self; } // (nixinate.lib.genDeploy.x86_64-linux self) // {
        # Validate machine config against golden files
        # NOTE: Golden tests validate that config hasn't changed from prior state.
        # This is regression testing — completely separate from topology generation.
        # Topology generates config; goldens validate config. Related but unrelated.
        # (Builder extracted to the Mayo golden tooling — ruling 2026-11-11.)
        validate-goldens = {
          type = "app";
          meta.description = "Validate machine config against golden files";
          program = lib.getExe (goldenApps.mkValidateGoldensApp {
            goldenDir = "${self}/goldens";
          });
        };

        # Check CI config against golden
        check-ci = {
          type = "app";
          meta.description = "Check CI config against golden file";
          program = lib.getExe (nixpkgs.writeShellApplication {
            name = "check-ci";
            runtimeInputs = [ nixpkgs.jq nixpkgs.diffutils nixpkgs.coreutils ];
            text = ''
              ${lib.getExe' nixpkgs.coreutils "echo"} "Checking CI configuration against golden..."
              nix eval --json .#ci.ci.github-actions 2>/dev/null | ${lib.getExe nixpkgs.jq} -S . > /tmp/current-ci.json
              if ${lib.getExe' nixpkgs.diffutils "diff"} -u "${self}/goldens/ci.json" /tmp/current-ci.json; then
                ${lib.getExe' nixpkgs.coreutils "echo"} "CI config matches golden"
              else
                ${lib.getExe' nixpkgs.coreutils "echo"} "CI configuration has changed from golden!"
                ${lib.getExe' nixpkgs.coreutils "echo"} "If intentional, update with:"
                ${lib.getExe' nixpkgs.coreutils "echo"} "  nix eval --json .#ci.ci.github-actions | jq -S . > goldens/ci.json"
                exit 1
              fi
            '';
          });
        };

        # Full config serialization for comparing between revisions
        # (Builder extracted to the Mayo golden tooling — ruling 2026-11-11.)
        dump-config = {
          type = "app";
          meta.description = "Dump full NixOS config to JSON (for comparing between git revisions)";
          program = lib.getExe (goldenApps.mkDumpConfigApp { });
        };

        # Revision comparison — the script lives in the Mayo golden tooling;
        # scripts/compare-configs.sh is a thin wrapper preserving the documented
        # interface.
        compare-configs = {
          type = "app";
          meta.description = "Compare NixOS configuration between git revisions";
          program = "${mayoLib.golden.compareConfigs}";
        };

        deploy-all = {
          type = "app";
          meta.description = "itsa make the pizza delivery";
          program = lib.getExe (nixpkgs.writeShellApplication {
            name = "deploy-all";
            runtimeInputs = with nixpkgs; [ nix jq figlet ];
            text = ''
               set -euo pipefail

              CONFIGS=$(nix flake show --json . | jq -r '.nixosConfigurations | keys[]' )

               if [ -z "$CONFIGS" ]; then
                 figlet "No deployable configurations found."
                 exit 1
               fi

               ARG="$1"

               figlet "Deploying to all hosts..."
               for config in $CONFIGS; do 
                 echo "------------------- Deploying $config -------------------"
                 nix run ".#$config" -- "$ARG" || figlet "$config HAS FAILED!!"
               done

               echo "All deployments finished."
            '';
          });
        };
        build-all = {
          type = "app";
          meta.description = "itsa make the pizzaz early";
          program = lib.getExe (nixpkgs.writeShellApplication {
            name = "build-all";
            runtimeInputs = with nixpkgs; [ nix jq figlet ];
            text = ''
              set -euo pipefail

              CONFIGS=$(nix flake show --json . | jq -r '.nixosConfigurations | keys[]' )

              if [ -z "$CONFIGS" ]; then
                figlet "No deployable configurations found."
                exit 1
              fi

              figlet "Building all hostnames"
              for config in $CONFIGS; do 
                echo "------------------- Deploying $config -------------------"
                nixos-rebuild build --flake ".#$config" || figlet "$config HAS FAILED!!"
              done

              echo "All deployments finished."
            '';
          });
        };
        # Re-exported from nix-github-ci (gitlab-ci consumption pattern) —
        # the scripts eval .#ci.ci.github-actions of THIS flake at runtime.
        generate-ci-workflow = nix-github-ci.apps.x86_64-linux.generate-ci-workflow;
        validate-ci-workflow = nix-github-ci.apps.x86_64-linux.validate-ci-workflow;
        ci = {
          type = "app";
          meta.description = "Show CI configuration info (machines, jobs, workflow status)";
          program = lib.getExe (nixpkgs.writeShellApplication {
            name = "ci-info";
            runtimeInputs = with nixpkgs; [ jq ];
            text = ''
              echo "=== NixOS CI/CD Configuration ==="
              echo ""
              echo "x86_64 machines (${toString (builtins.length ci.ci.machines.x86)}):"
              printf '${lib.concatMapStrings (m: "  - ${m}\\n") ci.ci.machines.x86}'
              echo ""
              echo "ARM machines (${toString (builtins.length ci.ci.machines.arm)}):"
              printf '${lib.concatMapStrings (m: "  - ${m}\\n") ci.ci.machines.arm}'
              echo ""
              echo "Total machines: ${toString (builtins.length ci.ci.machines.all)}"
              echo ""
              echo "Jobs defined: ${toString (builtins.length (builtins.attrNames ci.ci.jobs))}"
              printf '${lib.concatMapStrings (j: "  - ${j}\\n") (builtins.attrNames ci.ci.jobs)}'
              echo ""
              echo "Workflow file: .github/workflows/ci.yml"
              if [ -f .github/workflows/ci.yml ]; then
                echo "Status: present"
              else
                echo "Status: MISSING (run: nix run .#generate-ci-workflow > .github/workflows/ci.yml)"
              fi
            '';
          });
        };
        bargman-greeter-vm = {
          type = "app";
          program = "${self.nixosConfigurations.bargman-greeter-vm.config.system.build.vm}/bin/run-bargman-greeter-vm-vm";
        };
        bargman-greeter-vm-serial = {
          type = "app";
          program = toString (
            nixpkgs.writeShellApplication {
              name = "run-bargman-greeter-vm-serial";
              runtimeInputs = [ ];
              text = ''
                export QEMU_OPTS="-display none -serial mon:stdio ''${QEMU_OPTS:-}"
                exec ${self.nixosConfigurations.bargman-greeter-vm.config.system.build.vm}/bin/run-bargman-greeter-vm-vm "$@"
              '';
            }
          );
        };
        llm-bench = {
          type = "app";
          meta.description = "Benchmark Ollama models through LiteLLM gateway (cold + warm timings)";
          program = lib.getExe (nixpkgs.writeShellApplication {
            name = "llm-bench";
            runtimeInputs = with nixpkgs; [ openssh jq coreutils gnused ];
            text = builtins.readFile ./scripts/llm-bench.sh;
          });
        };
        # Read-only diagnostics (contrast llm-bench, which POSTs inference
        # requests and unloads models): live Ollama/OpenCode2 metrics for
        # timeout/CPU-saturation reports. No inference, no state changes.
        linda-llm-diag = {
          type = "app";
          meta.description = "Read-only Ollama/OpenCode2 metrics for LINDA (no inference, no state changes)";
          program = lib.getExe (nixpkgs.writeShellApplication {
            name = "linda-llm-diag";
            runtimeInputs = with nixpkgs; [ coreutils curl jq procps iproute2 systemd gnugrep gnused gawk sqlite ];
            text = builtins.readFile ./scripts/linda-llm-diag.sh;
          });
        };
      };

      # Nix-managed HuggingFace model packages (see pkgs/models/).
      # Plain attrset (not per-system): model derivations are platform-independent
      # data fetches, and `nix build .#models.qwen3-8b` resolves directly.
      models = {
        qwen3-8b = nixpkgs.callPackage ./pkgs/models/qwen3-8b.nix { };
        qwen3-30b-a3b = nixpkgs.callPackage ./pkgs/models/qwen3-30b-a3b.nix { };
        qwen3-coder-30b-a3b = nixpkgs.callPackage ./pkgs/models/qwen3-coder-30b-a3b.nix { };
        qwen25-vl-7b-instruct-awq = nixpkgs.callPackage ./pkgs/models/qwen25-vl-7b-instruct-awq.nix { };
        qwen25-vl-3b-instruct-awq = nixpkgs.callPackage ./pkgs/models/qwen25-vl-3b-instruct-awq.nix { };
        qwen38-27b = nixpkgs.callPackage ./pkgs/models/qwen38-27b.nix { };
        qwen25-7b-instruct = nixpkgs.callPackage ./pkgs/models/qwen25-7b-instruct.nix { };
      };

      packages = {
        "x86_64-linux" = {
          lightdm-webkit2-greeter = nixpkgs.callPackage ./pkgs/lightdm-webkit2-greeter.nix { };
          # minecraft-curseforge-atm10 = nixpkgs.callPackage ./pkgs/minecraft-curseforge/packs/atm10.nix {
          #   minecraft-curseforge = minecraft-curseforge-builder;
          # };
          # minecraft-curseforge-atm10-to-the-sky = nixpkgs.callPackage ./pkgs/minecraft-curseforge/packs/atm10-to-the-sky.nix {
          #   minecraft-curseforge = minecraft-curseforge-builder;
          # };
          minecraft-curseforge-all-the-mons = nixpkgs.callPackage ./pkgs/minecraft-curseforge/packs/all-the-mons.nix {
            minecraft-curseforge = minecraft-curseforge-builder;
          };
          squaremap-neoforge = nixpkgs.callPackage ./pkgs/minecraft-curseforge/squaremap.nix {
            moonrise-neoforge = self.packages.x86_64-linux.moonrise-neoforge;
          };
          moonrise-neoforge = nixpkgs.callPackage ./pkgs/minecraft-curseforge/moonrise.nix { };
          bargman-greeter-vm = self.nixosConfigurations.bargman-greeter-vm.config.system.build.vm;
          bargman-greeter-vm-bootloader = self.nixosConfigurations.bargman-greeter-vm.config.system.build.vmWithBootLoader;
          zentorch = zentorch;
          vllm-cpu = pkgsCpuVllm;
        } // (nixinate.lib.genImages.x86_64-linux self);
        "aarch64-linux" = mkUncompressedSdImages [
          self.nixosConfigurations.print-controller
          self.nixosConfigurations.display-1
          self.nixosConfigurations.arm-builder
          self.nixosConfigurations.arm-bootstrap
        ];
        "armv7l-linux" = mkUncompressedSdImages [
          self.nixosConfigurations.beta-one
        ];
      };

      nixosConfigurations = {
        beta-one = nixpkgs_stable.lib.nixosSystem {
          specialArgs = { topologyData = null; };
          modules = [
            "${nixpkgs_stable}/nixos/modules/installer/sd-card/sd-image-armv7l-multiplatform.nix"
            "${nixpkgs_stable}/nixos/modules/profiles/minimal.nix"
            ./machines/beta-one/1.nix
            {
              nixpkgs.hostPlatform = "armv7l-linux";
              _module.args = globalArgs // { hostname = "beta-one"; };
            }
          ];
        };

        display-1 = mkAarch64 "display-1" {
          host = topoIp "display-1";
          extraModules = [ ./users/build.nix ];
        };
        display-2 = mkAarch64 "display-2" {
          host = topoIp "display-2";
          extraModules = [ ./users/build.nix ];
        };
        arm-builder = mkAarch64 "arm-builder" {
          host = topoIp "arm-builder";
          dt = true; # Determinate Nix required — this machine IS the aarch64 remote builder
          extraModules = [
            ./users/deployment.nix
            ./users/build.nix
          ];
        };
        # Generic ARM bootstrap image — reusable for ALL ARM devices
        # No WG, no device-specific config, open SSH on port 22
        arm-bootstrap = nixpkgs_stable.lib.nixosSystem {
          specialArgs = { topologyData = null; };
          modules = [
            "${nixpkgs_stable}/nixos/modules/installer/sd-card/sd-image-aarch64.nix"
            "${nixpkgs_stable}/nixos/modules/profiles/minimal.nix"
            nixos-hardware.nixosModules.raspberry-pi-4
            secrix.nixosModules.default
            ./machines/arm-bootstrap
            {
              nixpkgs.overlays = [
                (final: super: {
                  makeModulesClosure = x: super.makeModulesClosure (x // { allowMissing = true; });
                })
              ];
              nixpkgs.hostPlatform = "aarch64-linux";
              networking.hostName = "arm-bootstrap";
              _module.args = globalArgs // {
                hostname = "arm-bootstrap";
                unstable = import nixpkgs_unstable { localSystem = "aarch64-linux"; config.allowUnfree = true; };
              };
            }
          ];
        };
        # Generic x86_64 bootstrap image — reusable for ALL x86_64 devices
        # Consumes assimilator-probe module for SSH, networking, discovery, diagnostics.
        # No WG, no device-specific config, no encrypted assets.
        x86-bootstrap = nixpkgs_stable.lib.nixosSystem {
          specialArgs = { topologyData = null; };
          modules = [
            nixinate.nixosModules.image-gen
            secrix.nixosModules.default
            # Assimilator-probe module — SSH, network, discovery, diagnostics, banner
            assimilator-probe.nixosModules.default
            # User modules — deploy (nixinate), inspect (read-only), John88 (console)
            "${assimilator-probe}/users/deployment.nix"
            "${assimilator-probe}/users/inspect.nix"
            ./machines/x86-bootstrap
            {
              nixpkgs.hostPlatform = "x86_64-linux";
              networking.hostName = "x86-bootstrap";
              _module.args = globalArgs // {
                hostname = "x86-bootstrap";
                unstable = import nixpkgs_unstable { localSystem = "x86_64-linux"; config.allowUnfree = true; };
              };
            }
          ];
        };
        print-controller = mkAarch64 "print-controller" {
          host = topoIp "print-controller";
          hardware = nixos-hardware.nixosModules.raspberry-pi-3;
          extraModules = [ ./server_services/klipper.nix ];
        };

        terminal-zero = mkX86_64 "terminal-zero" {
          host = topoIp "terminal-zero";
          extraModules = [
            ./modifier_imports/central-builder.nix
            nixos-hardware.nixosModules.lenovo-thinkpad-x220
            #   { environment.systemPackages = [ parsecgaming.packages.x86_64-linux.parsecgaming ]; }
          ];
        };
        terminal-nx-01 = mkX86_64 "terminal-nx-01" {
          host = topoIp "terminal-nx-01";
          extraModules = [
            ./users/build.nix
            {
              nixpkgs.config.nvidia.acceptLicense = true;
              environment.systemPackages = [
                parsecgaming.packages.x86_64-linux.parsecgaming
              ];
            }
          ];
        };

        cortex-alpha = mkX86_64 "cortex-alpha" {
          host = topoIp "cortex-alpha";
          extraModules = [
            ./environments/neovim.nix
            ./services/dynamic_domain_porkbun.nix
          ];
        };
        # pillar-of-autum — first machine assimilated via the assimilator-probe
        # x86-bootstrap workflow. Minimal librex11 (XLibre X11) headed system.
        # Spelling is "pillar-of-autum" — NOT "pillar-of-autumn".
        # Future purpose: AI inference backend (see documentation/ai-stack.md).
        pillar-of-autum = mkX86_64 "pillar-of-autum" {
          host = topoIp "pillar-of-autum";
          extraModules = [
            # librex11 — overlay xorg-server with xlibre-xserver + X11 drivers
            xlibre-overlay.nixosModules.overlay-xlibre-xserver
            xlibre-overlay.nixosModules.overlay-all-xlibre-drivers
            ./modifier_imports/xlibre-patch-compat.nix
            # theEnvHost's sandbox patch is verified against bubblewrap 0.11.0
            # only and hard-stops eval on any other version (see the input's
            # nix/bubblewrap-patched.nix). Our nixpkgs_stable now ships 0.12.0,
            # so pin the 0.11.0 derivation from the input's own locked nixpkgs
            # for this host instead of widening the input's `verified` list.
            # ({ ... }: {
            #     nixpkgs.overlays = [
            #       (_final: prev: {
            #         bubblewrap = operation.inputs.nixpkgs.legacyPackages.${prev.stdenv.hostPlatform.system}.bubblewrap;
            #       })
            #     ];
            #   })
            # # operation.nixosModules.theEnvHost
          ];
        };

        LINDA = mkX86_64 "LINDA" {
          nixpkgs = nixpkgs_unstable;
          host = topoIp "LINDA";
          buildOn = "remote";
          extraModules = [
            ./users/build.nix
            xlibre-overlay.nixosModules.overlay-xlibre-xserver
            xlibre-overlay.nixosModules.overlay-all-xlibre-drivers
            xlibre-overlay.nixosModules.nvidia-ignore-ABI
            ./modifier_imports/xlibre-patch-compat.nix
            denton-glasses.nixosModules.eye-tracking
            denton-glasses.nixosModules.voxtype
            LLM-CORE.nixosModules.opencode-fleet
            # operation.nixosModules.theRunner
            {
              programs.ratty = {
                enable = true;
                gpuBackend = "vulkan";
                gpuAdapter = "RTX 3060";
              };
              environment.systemPackages = [
                parsecgaming.packages.x86_64-linux.parsecgaming
              ];
            }
          ];
        };
        remote-worker = mkX86_64 "remote-worker" {
          host = topoIp "remote-worker";
          #debug = true;
          extraModules = [
            ./users/build.nix
            # Topology-derive owns johnbargman.net/.com vhosts (see topology/remote-worker.json).
            # Carmelsite client sites remain machine overlay (merge with topology nginx.enable).
            {
              services.nginx = {
                statusPage = true;
                virtualHosts = {
                  "csfinancialconsulting.com" = {
                    forceSSL = true;
                    enableACME = true;
                    # External IP 193.16.42.101 NATs to 10.0.1.42 (ens3)
                    listenAddresses = [ "10.0.1.42" ];
                    locations."/" = {
                      root = carmelsite.packages.x86_64-linux.default;
                    };
                  };
                  "csfincon.us" = {
                    forceSSL = true;
                    enableACME = true;
                    # External IP 193.16.42.101 NATs to 10.0.1.42 (ens3)
                    listenAddresses = [ "10.0.1.42" ];
                    locations."/" = {
                      root = carmelsite.packages.x86_64-linux.default;
                    };
                  };
                  # "carmel-staging.johnbargman.net" = {
                  #   useACMEHost = "johnbargman.net";
                  #   forceSSL = true;
                  #   listenAddresses = [ "193.16.42.101" "10.0.1.42" "10.88.127.50" ];
                  #   locations."/" = {
                  #     root = carmelsite.packages.x86_64-linux.default;
                  #   };
                  # };
                };
              };
            }
          ];

        };
        remote-builder = mkX86_64 "remote-builder" {
          extraModules = [ ./users/build.nix ];
          host = topoIp "remote-builder";
        };

        bargman-greeter-vm = nixpkgs_stable.lib.nixosSystem {
          specialArgs = { topologyData = null; };
          modules = [
            ./environments/i3wm_darthpjb.nix
            ./environments/bargman-greeter-vm.nix
            {
              _module.args = {
                inherit self;
                inherit bargman-assets;
              };
              networking.hostName = "bargman-greeter-vm";
              nixpkgs.hostPlatform = "x86_64-linux";
              system.stateVersion = "25.11";
            }
          ];
        };

        # ---- cluster-box (Malayalam passthrough) ----
        # UNMANAGED FLEET MEMBER — configuration owned by dlyon (GitLab).
        # This is a verbatim passthrough of Malayalam's nixosConfigurations.cluster-box.
        # No mkX86_64, no commonModules, no extraModules — the derivation is defined
        # entirely in the Malayalam repo. Both deploy paths (dlyon via LAN, John88 via
        # WireGuard) produce the identical system closure.
        #
        # Operational authority: dlyon (on-site, LAN deploy, push to GitLab)
        # Architectural authority: John88 (WireGuard deploy, approval of structural changes)
        #
        # nixinate uses Malayalam's LAN address (192.168.0.210:22) for dlyon's local deploys.
        # John88 deploys via WireGuard by cloning Malayalam directly and overriding nixinate
        # host at the command line, or by deploying from the Malayalam repo on LINDA.
        # The derivation is identical regardless of deploy path — same flake.lock inputs,
        # same NixOS configuration, same store path.
        #
        # Topology: 10.88.127.211 (WireGuard), 192.168.0.210 (LAN, eno1)
        # Hub: cortex-alpha
        #
        # DO NOT add this machine to managed topology transforms, golden tests,
        # or CI build jobs. The configuration lifecycle is managed externally.
        # See: documents/architecture-passthrough.md in the Malayalam repo.
        #
        # extendModules overrides nixinate args for WireGuard deployment from
        # this flake. The system derivation is identical — only _module.args.nixinate
        # changes, which is deployment metadata consumed by nixinate.lib.genDeploy,
        # not by any build script or service.
        cluster-box = malayalam.nixosConfigurations.cluster-box.extendModules {
          modules = [
            {
              _module.args.nixinate = lib.mkForce {
                host = topoIp "cluster-box"; # "10.88.127.211" from topology/shared.nix
                sshUser = "deploy";
                port = 1108;
              };
            }
          ];
        };
      };

      # Dormant machines: configuration preserved for golden tests but excluded
      # from nixosConfigurations to prevent accidental deployment.
      # Move back to nixosConfigurations when reactivating in person.
      dormantConfigurations = {
        local-nas = mkX86_64 "local-nas" {
          host = topoIp "local-nas";
        };
        alpha-one = mkX86_64 "alpha-one" {
          host = topoIp "alpha-one";
          extraModules = [ ./users/build.nix LLM-CORE.nixosModules.opencode-fleet { environment.systemPackages = [ parsecgaming.packages.x86_64-linux.parsecgaming ]; } ];
        };
        alpha-three = mkX86_64 "alpha-three" {
          host = topoIp "alpha-three";
          # debug = true;
          images = {
            raw = {
              enable = true;
              imageSize = "20G";
              espSize = "1024M";
              swapSize = "8G";
            };
            installer.enable = true;
          };
          extraModules = [
            ./users/build.nix
            hype-train-claw.nixosModules.zeroclaw
            ./services/zeroclaw.nix
            LLM-CORE.nixosModules.opencode-fleet
            {
              nixpkgs.config.nvidia.acceptLicense = true;
            }
          ];
        };
        # ---- gaming-host-1 (mayo-split Step 1: passthrough extraction) ----
        # The child flake (gitlab.com/mecha-team-zero/gaming-host-1) is the
        # standalone STAGING config. The parent fulfils production secrets here
        # via extendModules (LDR-001 D-08): host public key, default encrypt
        # keys, and every secrix ciphertext path → the parent's real files.
        # Service values remain child-declared. goldens/gaming-host-1.json is
        # unchanged (regeneration forbidden; a diff is an extraction bug).
        gaming-host-1 = gamingHost1.nixosConfigurations.gaming-host-1.extendModules {
          modules = [
            {
              # Fleet identity aggregation (public keys, NOT a secret). The child
              # carries only its own identity; the parent is the registry
              # aggregator (LDR-001 D-08 ruling: fleet identity is parent-side).
              programs.ssh.knownHosts = lib.mkForce (mkKnownHosts self.nixosConfigurations);
              secrix.hostPubKey = lib.mkForce (builtins.readFile ./secrets/public_keys/host_keys/gaming-host-1.pub);
              secrix.defaultEncryptKeys.John88 = lib.mkForce [
                (builtins.readFile ./secrets/public_keys/JOHN_BARGMAN_ED_25519.pub)
              ];
              secrix.services.determinate-flakehub-login.secrets.flakehub-token.encrypted.file =
                lib.mkForce ./secrets/flakehub_token;
              secrix.services."dynamic-johnbargman.net".secrets.porkbun_api_key.encrypted.file =
                lib.mkForce ./secrets/porkbun-api-bargman;
              secrix.services."dynamic-johnbargman.net".secrets.porkbun_secret_api_key.encrypted.file =
                lib.mkForce ./secrets/porkbun-api-bargman-secret-key;
              secrix.services.rclone-sync-game-backups.secrets.config-file.encrypted.file =
                lib.mkForce ./secrets/rclone-config-file;
              secrix.services.wireguard-wireg0.secrets.gaming-host-1.encrypted.file =
                lib.mkForce ./secrets/private_keys/wireguard/wg_gaming-host-1;
              secrix.system.secrets.dns01-porkbun.encrypted.file =
                lib.mkForce ./secrets/porkbun-dns01-envfile;
              _module.args.nixinate = lib.mkForce {
                host = topoIp "gaming-host-1";
                sshUser = "deploy";
                buildOn = "local";
                port = 1108;
                images = { };
                debug = false;
              };
            }
          ];
        };
        alpha-two = mkX86_64 "alpha-two" {
          host = topoIp "alpha-two";
          extraModules = [ ./users/build.nix { environment.systemPackages = [ parsecgaming.packages.x86_64-linux.parsecgaming ]; } ];
        };
        storage-array = mkX86_64 "storage-array" {
          host = topoIp "storage-array";
        };
        display-0 = mkAarch64 "display-0" {
          host = topoIp "display-0";
          hardware = nixos-hardware.nixosModules.raspberry-pi-3;
          extraModules = [ ./modifier_imports/minimal.nix ./modifier_imports/pi-firmware.nix ];
        };
      };

      # Structure checks (mayo:lib/mayo/lints — ruling 2026-11-11: the
      # structure-assurance methods are nix flake checks). A flake check must
      # EXECUTE its lint at build time: `nix flake check` only builds check
      # derivations, so a bare writeShellApplication would compile the script
      # and never run it. mkLintCheck wraps the runnable app in runCommand
      # (the formatting-check semantics) so violations fail the build.
      checks."x86_64-linux" =
        let
          mkLintCheck = name: runtimeInputs: text:
            let
              runner = nixpkgs.writeShellApplication {
                name = "run-${name}";
                meta.description = "Executed structure check: ${name}";
                runtimeInputs = [
                  nixpkgs.bash
                  nixpkgs.coreutils
                  nixpkgs.findutils
                  nixpkgs.gnugrep
                  nixpkgs.gnused
                ] ++ runtimeInputs;
                inherit text;
              };
            in
            nixpkgs.runCommand "check-${name}" { nativeBuildInputs = [ runner ]; } ''
              ${lib.getExe runner} && touch $out
            '';
        in
        {
          formatting = nixpkgs.runCommand "check-formatting"
            { buildInputs = [ nixpkgs.nixpkgs-fmt ]; }
            "nixpkgs-fmt --check ${self} && touch $out";

          # NOTE: --no-lambda-arg suppresses ALL unused lambda-arg warnings.
          # Intentional: handles idiomatic (final: super: {...}) overlay patterns.
          # Any new dead lambda args will be silently suppressed — audit annually.
          deadnix = mkLintCheck "deadnix" [ deadnix.packages.x86_64-linux.default ]
            ''exec ${lib.getExe' deadnix.packages.x86_64-linux.default "deadnix"} --fail --no-lambda-arg --no-lambda-pattern-names ${self}'';

          # ── structure lints (scripts from the Mayo layer, one per rule) ──
          structure-layer-boundary = mkLintCheck "layer-boundary" [ ]
            ''exec ${lib.getExe' nixpkgs.bash "bash"} ${mayoLib.lints.layerBoundary} ${mayo.lib}'';

          structure-api-freeze = mkLintCheck "api-freeze" [ ]
            ''exec ${lib.getExe' nixpkgs.bash "bash"} ${mayoLib.lints.apiFreeze} ${self}'';

          structure-anti-vendor = mkLintCheck "anti-vendor" [ ]
            ''exec ${lib.getExe' nixpkgs.bash "bash"} ${mayoLib.lints.antiVendor} ${self}'';

          # Eval-time invariant: the layer APIs resolve from consumer seams
          # alone (split-readiness — repo separation stays a directory move).
          split-ready =
            let
              minimalKetchup = import "${mayo.lib}/ketchup/topology_library.nix" {
                inherit lib;
                topologyDir = ./topology;
                pubKeyDir = ./secrets/public_keys/wireguard;
              };
              kRequired = [
                "registry"
                "mktopology"
                "generators"
                "validate"
                "utils"
                "mkHostsEntries"
                "mkKnownHosts"
                "hostNamesFromTopo"
                "deriveTopo"
                "coordToIp"
              ];
              mRequired = [ "rcloneTarget" "golden" "lints" ];
              missing =
                builtins.filter (a: !(minimalKetchup ? ${a})) kRequired
                ++ builtins.filter (a: !(mayoLib ? ${a})) mRequired;
            in
            if missing != [ ] then
              throw "split-ready: missing layer API attributes: ${toString missing}"
            else if builtins.length (builtins.attrNames minimalKetchup.generators) != 9 then
              throw "split-ready: ketchup.generators must expose exactly the nine generators"
            else
              nixpkgs.runCommand "check-split-ready" { } ''
                echo "split-ready: Ketchup and Mayo APIs resolve from consumer seams alone"
                touch $out
              '';

          # Eval-time invariant (D-08 clause 6): every machine carrying the
          # fleet-identity wiring must hold the full canonical mkKnownHosts
          # set. Extra entries (builder host keys: LINDA/remote-builder 21,
          # terminal-zero 20) are allowed; missing or altered canonical
          # entries are not. The excluded machines carry no wiring by design:
          # bootstrap images (arm-/x86-bootstrap), minimal profile (beta-one),
          # the QEMU test harness (bargman-greeter-vm), and the external
          # Malayalam passthrough (cluster-box).
          known-hosts-identity =
            let
              expected = mkKnownHosts self.nixosConfigurations;
              excluded = [ "arm-bootstrap" "bargman-greeter-vm" "beta-one" "cluster-box" "x86-bootstrap" ];
              machines = builtins.filter (n: !(builtins.elem n excluded)) (builtins.attrNames self.nixosConfigurations);
              entryOk = kh: n:
                let
                  e = kh.${n} or { };
                  x = expected.${n};
                in
                (e.publicKey or null) == (x.publicKey or null)
                && lib.sort builtins.lessThan (e.hostNames or [ ]) == lib.sort builtins.lessThan (x.hostNames or [ ]);
              badOf = name:
                let kh = self.nixosConfigurations.${name}.config.programs.ssh.knownHosts;
                in builtins.filter (n: !(kh ? ${n} && entryOk kh n)) (builtins.attrNames expected);
              bad = lib.concatMap (m: map (n: "${m}/${n}") (badOf m)) machines;
              nEntries = builtins.length (builtins.attrNames expected);
            in
            if bad != [ ] then
              throw "known-hosts-identity violated (machine/entry): ${lib.concatStringsSep ", " (lib.take 8 bad)}"
            else
              nixpkgs.runCommand "check-known-hosts-identity" { } ''
                echo "known-hosts-identity: ${toString (builtins.length machines)} machines carry all ${toString nEntries} canonical entries"
                touch $out
              '';

          golden-validation = nixpkgs.writeShellApplication {
            name = "run-golden-validation";
            meta.description = "Validate all machine configs against golden files";
            runtimeInputs = [ nixpkgs.jq nixpkgs.diffutils ];
            text = ''
              PASS=true
              for machine in ${lib.concatStringsSep " " (builtins.attrNames self.nixosConfigurations)}; do
                golden="${self}/goldens/$machine.json"
                if [ ! -f "$golden" ]; then
                  echo "Skipping $machine (no golden file)"
                  continue
                fi
                echo "Validating $machine..."
                current=$(nix run .#dump-config -- "$machine" | ${lib.getExe nixpkgs.jq} -S .)
                if echo "$current" | ${lib.getExe' nixpkgs.diffutils "diff"} -u "$golden" -; then
                  echo "  ✓ $machine matches golden"
                else
                  echo "  ✗ $machine differs from golden!"
                  PASS=false
                fi
              done
              if [ "$PASS" != "true" ]; then
                echo ""
                echo "Golden validation failed. If intentional, update with:"
                echo "  nix run .#dump-config -- <machine> > goldens/<machine>.json"
                exit 1
              fi
              echo ""
              echo "All golden validations passed"
            '';
          };

          topology-coverage =
            let
              # Mayo golden tooling (ruling 2026-11-11) — data-injected: the
              # exclusion list is fleet data (Secret-Sauce) and stays here.
              coverage = import mayoLib.golden.coverage {
                goldenDir = ./goldens;
                topologyMachines = builtins.attrNames topoRegistry.hosts;
                machineNames = builtins.attrNames (builtins.removeAttrs self.nixosConfigurations [
                  "beta-one"
                  "display-0"
                  "display-1"
                  "display-2"
                  "print-controller"
                  "bargman-greeter-vm"
                  "arm-bootstrap"
                  "x86-bootstrap"
                  "cluster-box"
                ]);
              };
            in
            if !coverage.isComplete then
              throw "Topology coverage incomplete. Missing: ${builtins.toJSON coverage.missing}"
            else
              nixpkgs.runCommand "topology-coverage-check" { } ''
                echo "Topology coverage: ${toString coverage.coveragePercent}%"
                echo "Machines: ${toString coverage.coveredCount}/${toString coverage.totalMachines}"
                touch $out
              '';

          bargman-greeter-login-test = nixpkgs.callPackage ./tests/bargman-greeter-login/default.nix {
            nixosModule = {
              imports = [ ./environments/i3wm_darthpjb.nix ./environments/bargman-greeter-vm.nix ];
              _module.args = {
                inherit self;
                inherit bargman-assets;
              };
            };
            resourceDir = ./tests/bargman-greeter-login/resources;
          };

          # Minecraft server lifecycle test:
          # Boots VM, waits for "Done", verifies RCON, sends stop, checks clean exit
          minecraft-server-test = nixpkgs.callPackage ./tests/minecraft-server/default.nix {
            minecraft-curseforge-all-the-mons = self.packages.x86_64-linux.minecraft-curseforge-all-the-mons;
            minecraft-curseforge-module = ./server_services/game_servers/minecraft-curseforge.nix;
          };
        };

      # CI data exposed under legacyPackages (not a standard flake output type)
      legacyPackages."x86_64-linux" = {
        ci-info = {
          x86-machines = ci.ci.machines.x86;
          arm-machines = ci.ci.machines.arm;
          all-machines = ci.ci.machines.all;
          job-count = builtins.length ci.ci.machines.all;
        };
        ci = ci;
      };
    };
}
