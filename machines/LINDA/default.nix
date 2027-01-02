# -------------------------- LINDACORE --------------------------
{ config
, pkgs
, self
, lib
, hostname
, pkgs_llm
, pkgsCuda
, LLM-CORE
, ...
}:
let
  # The beat DNA: one record per stream (machines/LINDA/beats.nix).
  beats = import ./beats.nix { };
in
{
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
    ../../services/gitlab-credentials.nix
    ../../modules/enable-wg-topology.nix
    ../../environments/i3wm_darthpjb.nix
    ../../environments/steam.nix
    ../../environments/code.nix
    ../../environments/neovim.nix
    ../../environments/communications.nix
    ../../environments/emacs.nix
    ../../environments/browsers.nix
    ../../environments/mudd.nix
    ../../environments/cad_and_graphics.nix
    ../../environments/3dPrinting.nix
    ../../environments/audio_visual_editing.nix
    ../../environments/general_fonts.nix
    ../../environments/video_call_streaming.nix
    ../../locale/input-methods.nix
    ../../environments/rtl-sdr.nix
    ../../modifier_imports/bluetooth.nix
    ../../environments/denton-glasses.nix
    ../../modifier_imports/memtest.nix
    ../../modifier_imports/hosts.nix
    ../../modifier_imports/zfs.nix
    ../../modifier_imports/virtualisation-libvirtd.nix
    ../../modifier_imports/virtualisation-vmware.nix
    ../../environments/sshd.nix
    ../../modifier_imports/cuda.nix
    ../../modifier_imports/remote-builder.nix
    ../../services/ollama.nix
  ];
  enableWgTopology.enable = true;

  programs.ssh.extraConfig = ''
    Host hyperhyper
      ControlMaster auto
      ControlPath /run/ssh-mux/%r@%h:%p
      ControlPersist 600
  '';

  networking.wireguard = {
    enable = true;
    interfaces = {
      wiregPS0 = {
        # ensure routes exist to other clients.
        postSetup = ''
          ${lib.getExe' pkgs.iproute2 "ip"} route add 10.75.69.0/24 dev wiregPS0
        '';
        postShutdown = ''
          ${lib.getExe' pkgs.iproute2 "ip"} route del 10.75.69.0/24 dev wiregPS0
        '';
        ips = [ "10.75.69.88/32" ];
        listenPort = 2107;
        privateKeyFile = config.secrix.services.wireguard-wireg0.secrets."${hostname}".decrypted.path;
        peers = [
          {
            publicKey = builtins.readFile "${self}/secrets/public_keys/wireguard/wg_acropolis_pub";
            allowedIPs = [
              "10.75.69.1/32"
              "10.75.69.0/24"
            ];
            endpoint = "143.223.151.15:2208";
            dynamicEndpointRefreshSeconds = 300;
            persistentKeepalive = 60;
          }
        ];
      };
    };
  };
  nix.gc.automatic = lib.mkForce false; # Never collect this nix-store and it's cache.
  # Upstream shield: the pinned nixpkgs-weekly dropped `services.varnish` but
  # kept `services.prometheus.exporters.varnish`, whose `instance` default
  # dereferences the removed module and kills config eval. Defining the option
  # means the broken default never evaluates. LINDA is the machine where the
  # fault escapes the golden serializer's tryEval guard; remove when upstream
  # fixes the exporter.
  services.prometheus.exporters.varnish.instance = null;
  services.sunshine = {
    enable = true;
    autoStart = true;
    openFirewall = true;
    capSysAdmin = true;
  };
  virtualisation.docker.enable = true;
  #programs.zoom-us.enable = true;
  environment.systemPackages = [
    self.inputs.nixpkgs_unstable.legacyPackages.x86_64-linux.looking-glass-client
    pkgs_llm.lutris
    pkgs_llm.signal-desktop
    self.inputs.nixpkgs_unstable.legacyPackages.x86_64-linux.scream
    pkgs.virtiofsd
    pkgs.gwe
    pkgs.virt-manager
    pkgs.librewolf
    self.inputs.star-citizen.packages.x86_64-linux.rsi-launcher-git
  ];
  nix = {
    settings = {
      download-buffer-size = 524288000;
      max-jobs = 30;
      cores = 0;
      extra-experimental-features = [ "nix-command" "flakes" "wasm-builtin" ];
      allow-import-from-derivation = true;
    };
    nrBuildUsers = 30;
  };
  services.printing.enable = true;
  services.guix.enable = true;
  #programs.adb.enable = true;
  users.users.John88.extraGroups = [ "adbusers" ];
  systemd.user.services = {
    obsidian = {
      description = "thunderbird-autostart";
      wantedBy = [ "graphical-session.target" ];
      serviceConfig = {
        Restart = "always";
        ExecStart = ''
          ${lib.getExe pkgs.thunderbird}
        '';
        PassEnvironment = "DISPLAY XAUTHORITY";
      };
    };
    dino = {
      description = "dino-autostart";
      wantedBy = [ "graphical-session.target" ];
      serviceConfig = {
        Restart = "always";
        ExecStart = ''
          ${lib.getExe pkgs.dino}
        '';
        PassEnvironment = "DISPLAY XAUTHORITY";
      };
    };
    discord = {
      description = "discord-autostart";
      wantedBy = [ "graphical-session.target" ];
      serviceConfig = {
        Restart = "always";
        ExecStart = ''
          ${lib.getExe pkgs.discord}
        '';
        PassEnvironment = "DISPLAY XAUTHORITY";
      };
    };
    scream-ivshmem = {
      enable = true;
      description = "Scream br0";
      serviceConfig = {
        ExecStart = "${lib.getExe pkgs.scream} -u -i br0 -p 4010";
      };
      wantedBy = [ "multi-user.target" ];
      requires = [ "pipewire.service" ];
    };
  };
  systemd.tmpfiles.rules = [
    "f /dev/shm/looking-glass 0660 John88 qemu-libvirtd -"
    "d /rendercache 0755 John88 users"
    "d /run/ssh-mux 0755 John88 users"
    # Beat artifacts. /speed-storage is root-owned, so the unit cannot mkdir.
    "d /speed-storage/beats 0755 John88 users"
    "d ${dirOf beats.feedback.artifact} 0755 John88 users"
    # Backup readability for rclone targets (runs as John88) — win11-gaming-*
    "a+ /var/lib/libvirt/images/win11-base-gaming.qcow2 - - - - u:John88:r--"
    "a+ /var/lib/libvirt/qemu/win-11-gaming-base.xml - - - - u:John88:r--"
    "a+ /var/lib/libvirt/qemu/nvram/win-11-base_VARS.fd - - - - u:John88:r--"
    "a+ /var/lib/libvirt/swtpm/d9377588-28e4-4257-905a-95012babe705/tpm2 - - - - u:John88:r-x"
    "a+ /var/lib/libvirt/swtpm/d9377588-28e4-4257-905a-95012babe705/tpm2/tpm2-00.permall - - - - u:John88:r--"
  ];
  boot = {
    tmp.useTmpfs = false;
    supportedFilesystems = [
      "zfs"
      "ntfs"
    ];
    zfs.extraPools = [
      "speed-storage"
      "bulk-storage"
    ];
    loader = {
      systemd-boot.enable = true;
      systemd-boot.configurationLimit = 20;
      efi.canTouchEfiVariables = true;
    };
    initrd = {
      availableKernelModules = [
        "vfio_pci"
        "vfio_iommu_type1"
        "vfio"
        "nvme"
        "xhci_pci"
        "ahci"
        "usb_storage"
        "usbhid"
        "uas"
        "sd_mod"
        #"nvidia-drm"
      ];
      kernelModules = [ "vfio_pci" ];
    };
    #kernelPackages= pkgs.linuxPackages_5_18;
    kernelModules = [
      "vfio_pci"
      "vfio_iommu_type1"
      "vfio"
      "kvm-amd"
    ];
    # R24: claim both functions (GPU 4d:00.0 + HD-audio 4d:00.1) before
    # snd_hda_intel can bind. Boot-time binding avoids the D-state wedge
    # caused by runtime rebind while PipeWire holds the codec (quirk #2).
    # D-1 amended: USB controller 46:00.0 (ASMedia, host keyboard/mouse/
    # webcam) is intentionally excluded — it must stay host-bound.
    extraModprobeConfig = ''
      options vfio-pci ids=10de:1c81,10de:0fb9
    '';
    kernelParams = [
      "video=HDMI-A-1:1920x1080@60"
      "video=HDMI-A-2:3840x2160@60"
      "video=DP-2:1920x1080@60"
      "quiet"
      "splash"
      "rd.systemd.show_status=false"
      "rd.udev.log_level=3"
      "acpi_enforce_resources=lax"
      "amd_iommu=on"
      "amd_pstate=active"
    ];
    extraModulePackages = [ ];
  };

  # Set your time zone.
  time.timeZone = "Etc/UTC";
  services.xserver.enable = true;
  services.xserver.videoDrivers = [ "nvidia" ];
  services.xserver.displayManager.setupCommands = ''
    ${lib.getExe pkgs.xrandr} \
      --output HDMI-0 --mode 1920x1080 --pos 0x0 --rotate right \
      --output HDMI-1 --primary --mode 3840x2160 --pos 1080x0 --rotate normal \
      --output DP-3 --mode 1920x1080 --pos 4920x0 --rotate left
  '';
  services.pipewire = {
    extraConfig.pipewire-pulse = {
      "50-discord-block-source-volume" = {
        "pulse.rules" = [
          {
            matches = [
              { application.process.binary = "Discord"; }
              { application.process.binary = ".Discord-wrapped"; }
              { application.process.binary = "discord"; }
              { application.process.binary = "*[Dd]iscord*"; }
            ];
            actions = {
              quirks = [ "block-source-volume" ];
            };
          }
        ];
      };
      "50-vivaldi-block-source-volume" = {
        "pulse.rules" = [
          {
            matches = [
              { application.process.binary = "*[V]ivaldi*"; }
            ];
            actions = {
              quirks = [ "block-source-volume" ];
            };
          }
        ];
      };
    };
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  hardware = {
    sane.enable = true;
    graphics.enable = true;
    cpu.amd.updateMicrocode = config.hardware.enableRedistributableFirmware;
    graphics.enable32Bit = true;
    nvidia = {
      package = config.boot.kernelPackages.nvidiaPackages.beta;
      nvidiaSettings = true;
      open = false;
      modesetting.enable = true;
      powerManagement.enable = true;
    };
  };

  networking = {
    interfaces = {
      #      "bond0".useDHCP = true;
      # F11: LAN identity/DHCP lives on br0; the member NIC is bridged only.
      br0 = {
        useDHCP = true;
      };
      enp69s0f0 = {
        useDHCP = false;
      };
      enp69s0f1 = {
        useDHCP = true;
      };
    };
    firewall.interfaces = {
      "br0".allowedTCPPorts = [
        2108
        4010
        1108
        5201
        27015
        4549
        24070
      ];
      "br0".allowedTCPPortRanges = [
        {
          from = 17780;
          to = 17785;
        }
        {
          from = 47984;
          to = 48010;
        }
      ];
      "wireg0".allowedTCPPorts = [
        80
        1108
        5201
        42420
      ];

      "br0".allowedUDPPorts = [
        2108
        2107
        1108
        4010
        27015
        4175
        4179
        4171
      ];
      "br0".allowedUDPPortRanges = [
        {
          from = 17780;
          to = 17785;
        }
        {
          from = 27031;
          to = 27036;
        }
        {
          from = 47984;
          to = 48010;
        }
      ];

    };
    #    bonds."bond0" = {
    #      interfaces = [ "enp69s0f1" "enp69s0f0" ];
    #      driverOptions = {
    #        mode = "active-backup";
    #        miimon = "100";
    #      };
    #    };

    #hostName = "LINDACORE";
    hostId = "b4120de4";
    # F11: br0 restoration — required by the win-11-gaming-base domain
    # (libvirt bridge network 'br0'; launch failed with "Cannot get
    # interface MTU on 'br0': No such device"). Also the correct backing
    # for the Scream service (-i br0) above.
    bridges = {
      "br0" = {
        interfaces = [ "enp69s0f0" ];
      };
    };
    useDHCP = false;
    wireless = {
      enable = false; # Enables wireless support via wpa_supplicant.
      userControlled = true;
      interfaces = [ "wlp72s0" ];
    };
  };

  # secrix secret declarations for MCP tokens
  secrix.system.secretsDir = {
    permissions = "0555";
    user = "root";
    group = "users";
  };
  secrix.system.secrets.github-PAT-token = {
    encrypted.file = "${self}/secrets/github-PAT-token";
    decrypted = {
      user = "John88";
      group = "users";
      mode = "0440";
    };
  };
  secrix.system.secrets.nvidia-ai-token = {
    encrypted.file = "${self}/secrets/nvidia-ai-token";
    decrypted = {
      user = "John88";
      group = "users";
      mode = "0440";
    };
  };
  secrix.system.secrets.anthropic-ai-token = {
    encrypted.file = "${self}/secrets/anthropic-ai-token";
    decrypted = {
      user = "John88";
      group = "users";
      mode = "0440";
    };
  };

  secrix.system.secrets.gitlab-PAT-token = {
    encrypted.file = "${self}/secrets/gitlab-god-token";
    decrypted = {
      user = "John88";
      group = "users";
      mode = "0440";
    };
  };
  secrix.system.secrets.openrouter-master-token = {
    encrypted.file = "${self}/secrets/openrouter-master-token";
    decrypted = {
      user = "John88";
      group = "users";
      mode = "0440";
    };
  };
  secrix.system.secrets.LINDA-openCODE-token = {
    encrypted.file = "${self}/secrets/LINDA-openCODE-token";
    decrypted = {
      user = "John88";
      group = "users";
      mode = "0440";
    };
  };
  secrix.system.secrets.LINDA-xAI-token = {
    encrypted.file = "${self}/secrets/LINDA-xAI-token";
    decrypted = {
      user = "John88";
      group = "users";
      mode = "0440";
    };
  };
  secrix.system.secrets.mimo-token-plan-ai-key = {
    encrypted.file = "${self}/secrets/mimo-token-plan-ai-key";
    decrypted = {
      user = "John88";
      group = "users";
      mode = "0440";
    };
  };
  secrix.system.secrets.litellm-master = {
    encrypted.file = "${self}/secrets/litellm-master";
    decrypted = {
      user = "John88";
      group = "users";
      mode = "0440";
    };
  };

  # # operation runner registration token. Service-scoped so it exists only
  # # while the runner unit is up; the unit reads it via LoadCredential.
  # secrix.services.linda.secrets.LINDA-runner-token = {
  #   encrypted.file = "${self}/secrets/LINDA-runner-token";
  #   decrypted = {
  #     user = "linda";
  #     group = "linda";
  #     mode = "0400";
  #   };
  # };
  #
  # # operation runner instance. Service-scoped so it exists only while the
  # # runner unit is up; the unit reads the token via LoadCredential.
  # services.theRunner.instances.linda = {
  #   serverUrl = "wss://operation.staging.platonic.systems";
  #   serverPublicKey = "da4c7a63a4a6bdfcdf7225ea81797070a4053bc17f759f89eac92eedd80f96d3";
  #   groupName = "darthpjb";
  #   runnerName = "LINDA";
  #   groupIdFile = config.secrix.services.linda.secrets.LINDA-runner-token.decrypted.path;
  # };

  # OpenCode fleet configuration — full fleet with MCP servers
  services.opencode-fleet = {
    enable = true;
    user = "John88";
    home = "/home/pokej";
    # LINDA runs its own 3x3 local-inference matrix, not the LLM-CORE fleet.
    # No theme: agent names stay reflex-qwen4 / reader-ornith / editor-inkling.
    theme = null;
    fleetFile = ./fleet.nix;
    # The heartbeat flow, defined in heartbeat-flow.nix. It replaces the
    # built-in flow set, which seats agents this fleet does not have.
    flowsFile = ./heartbeat-flow.nix;
    # Fire the heartbeat flow on its beat from beats.nix (every two hours).
    heartbeat.enable = true;
    heartbeat.interval = beats.heartbeat.interval;
    # V2 session server from the fleet module. Replaces the V1
    # opencode-web user unit. LibreWolf opens once; closing it leaves
    # the server up.
    userService = {
      enable = true;
      browserLaunch = true;
      port = 4108;
    };
    mcp.git = {
      enable = true;
      extraArgs = [ "--repository" "/home/pokej/NixOS-Configuration" ];
    };
    mcp.filesystem = {
      enable = true;
      paths = [ "/home/pokej" "/speed-storage" "/nix/store" "/home/pokej/NixOS-Configuration" ];
    };
    mcp.time.enable = false;
    mcp.sqlite.enable = false;
    mcp.playwright.enable = false;
    mcp.github = {
      enable = false;
      tokenFile = config.secrix.system.secrets.github-PAT-token.decrypted.path;
    };
    mcp.gitlab = {
      enable = false;
      tokenFile = config.secrix.system.secrets.gitlab-PAT-token.decrypted.path;
    };
    mcp.prometheus = {
      enable = false;
      prometheusUrl = "http://10.88.127.3:8080";
    };
    mcp.nix-mcp.enable = false;
    providers.openrouter = {
      enable = true;
      apiKeyFile = config.secrix.system.secrets.openrouter-master-token.decrypted.path;
    };
    providers.opencode-go = {
      enable = true;
      apiKeyFile = config.secrix.system.secrets.LINDA-openCODE-token.decrypted.path;
    };
    providers.xiaomi-token-plan-sgp = {
      enable = true;
      apiKeyFile = config.secrix.system.secrets.mimo-token-plan-ai-key.decrypted.path;
    };
    providers.xai = {
      enable = true;
      apiKeyFile = config.secrix.system.secrets.LINDA-xAI-token.decrypted.path;
    };
    providers.litellm = {
      enable = true;
      apiKeyFile = config.secrix.system.secrets.litellm-master.decrypted.path;
    };
    providers.nvidia = {
      enable = true;
      apiKeyFile = config.secrix.system.secrets.nvidia-ai-token.decrypted.path;
    };
    providers.anthropic = {
      enable = true;
      apiKeyFile = config.secrix.system.secrets.anthropic-ai-token.decrypted.path;
    };
    # Goal is configured for both OpenCode generations by separate Nix-built
    # server configs. Preserve the existing V2 CLI preferences when the goal
    # plugin is added to cli.json.
    plugins.goal.enable = true;
    cli.settings = {
      theme = { name = "vercel"; };
      diffs = { wrap = "word"; };
      session = {
        sidebar = "auto";
        scrollbar = false;
        thinking = "show";
      };
      animations = true;
    };
    # Nix-authoritative web-UI settings: served read-only at
    # GET /api/web-settings and overlaid by the web app on every load (theme,
    # colour scheme, inbox layout, notification toggles and sounds). Capture
    # from the live browser with capture-web-settings.py; UI edits are
    # session-only and revert on reload.
    webSettings = import ./web-settings.nix;
  };

  # ── Feedback beat — the second stream (see beats.nix) ────────────────
  # The LLM-CORE module schedules exactly one flow (heartbeat). Feedback —
  # a slower observer of heartbeat's write-time proof — is a repo-local
  # unit in the same shape: timer → wrapper → opencode2 run on its own
  # persistent named session (own loop, own compaction). The wrapper records
  # the deterministic proof (filesystem mtime vs claimed content, zero
  # tokens) before the model interprets it; the flow's seat is read-only by
  # permission (fleet.nix ops.reader), LINDA's equivalent of a Plan-mode
  # gate. Extra beats follow this same pattern until the module grows a
  # beats.<name> option.
  systemd.services.beat-feedback =
    let
      b = beats.feedback;
      fleetCfg = config.services.opencode-fleet;
      serverUrl = "http://${fleetCfg.userService.hostname}:${toString fleetCfg.userService.port}";
      # The V2 state contract, mirroring the module's own opencode2 wrapper:
      # without it this run writes a second state tree under the fleet user's
      # home and shares opencode.db with the live server (LLM-CORE
      # lib/heartbeat.nix calls this the seam to re-check when opencode-v2
      # moves). The binary is LLM-CORE's patched no-server-auth v2 package.
      opencode2 = LLM-CORE.packages.${pkgs.stdenv.hostPlatform.system}.opencode-v2;
      # The brief comes from the flow data — heartbeat-flow.nix stays the
      # single source, exactly as the module derives its heartbeat brief
      # from the flow's leaf. An unknown flow or leaf fails evaluation.
      flowsData = import ./heartbeat-flow.nix { inherit lib; };
      feedbackFlow =
        let f = lib.findFirst (f: f.name == b.flow) null flowsData.ships.linda.flows;
        in if f == null then throw "beat-feedback: flow '${b.flow}' not found in heartbeat-flow.nix"
        else f;
      feedbackLeaf = builtins.head (builtins.attrValues feedbackFlow.leaves);
      agentId = "USS-LINDA/drone-bay/${feedbackLeaf.seat}";
      briefFile = pkgs.writeText "feedback-brief.md" ''
        ${feedbackLeaf.brief}

        Contract: the heartbeat writes every ${toString b.expecting.every}s.
        It is late only when drift_s exceeds ${toString (b.expecting.every + b.expecting.slack)}.
        There is no lower bound: any smaller drift_s is healthy.
        Your observation record, written by the wrapper before this run:
        ${b.artifact}
      '';
      feedbackRun = pkgs.writeShellApplication {
        name = "feedback-run";
        runtimeInputs = [ opencode2 pkgs.coreutils pkgs.curl pkgs.jq ];
        text = ''
          target=${beats.heartbeat.artifact}
          obs=${b.artifact}
          report=${b.report}
          every=${toString b.expecting.every}
          slack=${toString b.expecting.slack}
          title=${b.session}

          # Tier 0 — the deterministic record (zero tokens). written_at is
          # the filesystem mtime: when the file was actually written.
          # content_time is what the file claims. Their agreement is
          # itself a proof; divergence means something other than the
          # heartbeat wrote it (drift policy: generated-only).
          now=$(date -u +%s)
          if [ -e "$target" ]; then
            mtime=$(stat -c %Y "$target")
            content=$(tr -d '\n' < "$target" || true)
            # `date -d ""` succeeds (midnight today), so reject empty content.
            content_epoch=0
            if [ -n "$content" ]; then
              content_epoch=$(date -u -d "$content" +%s 2>/dev/null || echo 0)
            fi
            drift=$(( now - mtime ))
            if [ "$drift" -gt $(( every + slack )) ]; then
              status=late
            elif [ $(( content_epoch - mtime )) -gt 60 ] || [ $(( mtime - content_epoch )) -gt 60 ]; then
              status=diverged
            else
              status=ok
            fi
          else
            mtime=0
            content=""
            drift=-1
            status=missing
          fi

          jq -nc \
            --argjson now "$now" \
            --arg target "$target" \
            --argjson mtime "$mtime" \
            --arg content "$content" \
            --argjson drift "$drift" \
            --arg status "$status" \
            --argjson every "$every" \
            '{beat:"feedback", observed_at:($now|todateiso8601), target:$target,
              content_time:$content, written_at:($mtime|todateiso8601),
              drift_s:$drift, expected_every_s:$every, status:$status}' \
            >> "$obs"

          # Tier 1 — interpretation on the persistent session: resolve (or
          # create) this beat's own named session, so feedback accumulates
          # its own compacting loop, distinct from LINDA_Heartbeat.
          server=${serverUrl}
          if ! sessions=$(curl -sf "$server/api/session"); then
            echo "beat-feedback: server not reachable at $server" >&2
            exit 1
          fi
          session_id=$(jq -r --arg t "$title" \
            '[.data[] | select((.title // "") == $t) | .id][0] // empty' <<< "$sessions")
          if [ -z "$session_id" ]; then
            session_id=$(curl -sf -X POST "$server/api/session" \
              -H 'Content-Type: application/json' \
              -d "{\"title\":$(jq -Rn --arg t "$title" '$t')}" \
              | jq -r '.data.id // .id // empty') || true
          fi
          if [ -z "$session_id" ]; then
            echo "beat-feedback: failed to resolve/create session '$title' on $server" >&2
            exit 1
          fi

          # The model is the seat's own, passed every run: a model saved on
          # the session overrides the agent file. The run's exit status
          # fails the unit; compaction is still queued below.
          rc=0
          opencode2 --server "$server" run \
            --session "$session_id" \
            --agent "${agentId}" \
            --model "${b.model}" \
            "$(cat "${briefFile}")" 2>&1 | tee -a "$report" || rc=$?

          ${lib.optionalString (feedbackFlow.compact or false) ''
          # The flow declares compact = true: contract this session after
          # the run so the next observation starts from a compacted
          # history (delivery=steer runs the summary before the session's
          # next model call).
          if ! curl -sf -X POST "$server/api/session/$session_id/compact" \
            -H 'Content-Type: application/json' \
            -d '{"delivery":"steer"}' >/dev/null; then
            echo "beat-feedback: failed to queue compaction for session '$session_id' on $server" >&2
          fi
          ''}

          exit "$rc"
        '';
      };
    in
    {
      description = "Feedback beat — observes heartbeat write-time evidence";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      serviceConfig = {
        Type = "oneshot";
        User = fleetCfg.user;
        WorkingDirectory = dirOf b.artifact;
        ExecStart = lib.getExe feedbackRun;
      };
      # Same environment as the module's heartbeat unit: fleet user's HOME
      # plus the V2 state contract (belt and braces over the wrapper's own
      # exports — the heartbeat path is proven with both).
      environment = {
        HOME = fleetCfg.home;
        OPENCODE_APP_NAME = fleetCfg.v2Paths.appName;
        OPENCODE_DATA_HOME = fleetCfg.v2Paths.dataHome;
        OPENCODE_STATE_HOME = fleetCfg.v2Paths.stateHome;
        OPENCODE_CACHE_HOME = fleetCfg.v2Paths.cacheHome;
        OPENCODE_CONFIG_DIR = fleetCfg.v2Paths.globalConfigDir;
        OPENCODE_DB = "${fleetCfg.v2Paths.dataHome}/opencode.db";
      };
    };

  systemd.timers.beat-feedback = {
    description = "Schedule the feedback beat";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      # Odd hours from beats.nix — never collides with heartbeat's ticks.
      OnCalendar = beats.feedback.interval;
      Persistent = true;
      Unit = "beat-feedback.service";
    };
  };

}
