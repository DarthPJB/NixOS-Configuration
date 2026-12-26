# -------------------------- LINDACORE --------------------------
{ config
, pkgs
, self
, lib
, hostname
, pkgs_llm
, pkgsCuda
, ...
}:
let
  # The fleet V1 wrapper installed by services.opencode-fleet (LLM-CORE):
  # exports the /var/lib/opencode + /etc/opencode path contract so the web
  # service shares history and settings with the CLI.
  opencode-v1 = "${config.system.path}/bin/opencode";

  opencode-web-launcher = pkgs.writeShellApplication {
    name = "opencode-web-launcher";
    runtimeInputs = [ pkgs.librewolf pkgs.curl ];
    text = ''
      ${opencode-v1} web --port 4108 &
      ${lib.getExe pkgs.curl} --silent --fail --connect-timeout 2 --retry 30 --retry-connrefused --retry-delay 1 --output /dev/null http://127.0.0.1:4108/
      exec ${lib.getExe pkgs.librewolf} http://127.0.0.1:4108
    '';
  };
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
  # CUDA-capable Ollama (the nixpkgs module's supported surface - the old
  # `acceleration` option was removed in favour of package variants). A CUDA
  # build still serves CPU requests, so the hot model stays pinned to CPU via
  # its Modelfile num_gpu 0.
  services.ollama.package = lib.mkForce pkgsCuda.ollama-cuda;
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
    opencode-web = {
      description = "opencode-web-autostart";
      wantedBy = [ "graphical-session.target" ];
      # System-level PATH contract: the full system profile, so the opencode
      # bash tool (and its MCP children) see nix, git and standard tooling.
      # Without this, NixOS stamps the unit with only the minimal default
      # service PATH (coreutils/findutils/gnugrep/gnused/systemd) and the
      # bash tool environment comes up stripped. System-level only
      # (config.system.path); a per-user/home-manager deployment would need
      # the user profile path instead — deferred.
      path = [ config.system.path ];
      serviceConfig = {
        Restart = "always";
        ExecStart = lib.getExe opencode-web-launcher;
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
    # No workflow seats for this fleet (the built-in flows reference the
    # default fleet's roster and would fail validation).
    flows = { };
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
#  LLM-CORE must be updated to support generic provider names  
  #  providers.anthropic = {
  #    enable = true;
  #    apiKeyFile = config.secrix.system.secrets.anthropic-ai-token.decrypted.path; 
  #  };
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
  };

}
