# machines/pillar-of-autum/default.nix
#
# pillar-of-autum — ASUS NUC14RVH-B (Intel Core Ultra 5 125H)
#
# First machine assimilated via the assimilator-probe x86-bootstrap workflow.
# Initial intention: a minimal librex11 (XLibre X11) headed system, similar in
# shape to alpha-one (i3 + lightdm), deployed over the probe via nixinate.
#
# NOTE: spelling is "pillar-of-autum" — NOT "pillar-of-autumn". The extra n is
# a known misspelling and must not appear in code, topology, or goldens.
#
# XLibre X11 (librex11) is provided by the xlibre-overlay flake input, passed
# through extraModules in flake.nix (flake inputs cannot be referenced from
# this file's imports — see machines/x86-bootstrap/default.nix header).
#
# Future purpose: AI inference backend for the fleet LiteLLM gateway
# (see documentation/ai-stack.md — "Additional backends: pillar-of-autum").
{ config
, lib
, pkgs
, pkgs_llm
, self
, hostname
, ...
}:
{
  imports = [
    # Include the results of the hardware scan (probe hardware, USB boot layout).
    ./hardware-configuration.nix
    # Topology-driven WireGuard client (wg plane, hub = cortex-alpha).
    ../../modules/enable-wg-topology.nix
    # Headed environment: i3 + lightdm + bargman greeter (same as alpha-one).
    ../../environments/i3wm_darthpjb.nix
    # Ollama inference service (CPU-only + Vulkan iGPU, WireGuard-bound).
    ./ollama.nix
    # Fleet telemetry exporters (node + smartctl on wireg0).
    ../../environments/metrics.nix
    # Fold-down control plane: monitoring, LiteLLM gateway, Open-WebUI.
    (import ../../services/prometheus.nix {
      fqdn = "johnbargman.net";
      listen-addr = "10.88.127.110";
      grafana-listen-addr = "10.88.127.110";
      retention-time = "90d";
      retention-size = "50GB";
      firewall-interface = "wireg0";
      litellm-target = "127.0.0.1:4000";
      litellm-hostname = "pillar-of-autum";
    })
    ../../services/litellm.nix
    ../../services/ollama-ui.nix
    (import ../../services/acme_server.nix {
      fqdn = "johnbargman.net";
      secretName = "dns01-porkbun";
      secretFile = ../../secrets/porkbun-dns01-envfile;
      extraDomainNames = [ "*.johnbargman.net" ];
    })
    # LiteLLM's database before the Gate 2 dump/restore.
    (import ../../server_services/postgres.nix {
      dataDirRoot = "/var/lib/postgresql";
      firewall-interface = "wireg0";
    })
  ];

  enableWgTopology.enable = true;

  # ── Fold-down control plane ──────────────────────────────────
  # pillar becomes the LiteLLM gateway and the local monitoring host while
  # alpha-three stays running as the rollback target until Gate 2.
  security.acme.defaults.email = "commander@johnbargman.net";

  services.litellm = {
    port = 4000;
    environmentFileSecret = ../../secrets/litellm-env;
    callbacks = [ "prometheus" ];
    requestTimeout = 28800;
    # Ollama binds the WG address only (not loopback), so the gateway reaches
    # the co-located backend on 10.88.127.110.
    backends = import ../../services/litellm-backends.nix {
      pillarUrl = "http://10.88.127.110:11434/v1";
    };
  };

  # Keep the gateway and UI timeouts aligned with alpha-three while the
  # topology-generated vhosts settle in.
  services.nginx.virtualHosts."agentic-gateway.johnbargman.net".locations."/".extraConfig = ''
    proxy_read_timeout 1200s;
    proxy_connect_timeout 10s;
    proxy_send_timeout 1200s;
    proxy_socket_keepalive on;
  '';
  services.nginx.virtualHosts."ollama.johnbargman.net".locations."/".extraConfig = ''
    proxy_read_timeout 1200s;
    proxy_connect_timeout 10s;
    proxy_send_timeout 1200s;
    proxy_socket_keepalive on;
  '';
  # Metrics are scrape-only on loopback; never expose them through nginx.
  services.nginx.virtualHosts."agentic-gateway.johnbargman.net".locations."/metrics" = {
    return = "404";
  };

  secrix.system.secrets.litellm-master = {
    encrypted.file = ../../secrets/litellm-master;
    decrypted = {
      user = "John88";
      group = "users";
      mode = "0440";
    };
  };
  secrix.system.secrets.open-webui-env = {
    encrypted.file = ../../secrets/litellm-openai-env;
    decrypted = {
      user = "John88";
      group = "users";
      mode = "0440";
    };
  };

  # # operation env-host registration token. Service-scoped so it exists only
  # # while the env-host unit is up; the unit reads it via LoadCredential.
  # secrix.services.pillar-of-autum.secrets.pillar-of-autum-env-host-token = {
  #   encrypted.file = ../../secrets/pillar-of-autum-env-host-token;
  #   decrypted = {
  #     user = "pillar-of-autum";
  #     group = "pillar-of-autum";
  #     mode = "0400";
  #   };
  # };
  #
  # # operation env-host instance. Service-scoped so it exists only while the
  # # env-host unit is up; the unit reads the token via LoadCredential.
  # services.theEnvHost.instances.pillar-of-autum = {
  #   serverUrl = "wss://operation.staging.platonic.systems";
  #   serverPublicKey = "da4c7a63a4a6bdfcdf7225ea81797070a4053bc17f759f89eac92eedd80f96d3";
  #   groupName = "darthpjb";
  #   envHostName = "pillar-of-autum";
  #   groupIdFile = config.secrix.services.pillar-of-autum.secrets.pillar-of-autum-env-host-token.decrypted.path;
  # };

  # ── Headed system (librex11 / XLibre X11) ─────────────────────
  # The X server itself is overlaid to xlibre-xserver by
  # xlibre-overlay.nixosModules.overlay-xlibre-xserver (flake.nix).
  # Intel Core Ultra 5 125H integrated graphics — modesetting driver.
  # lightdm + i3 are enabled by environments/i3wm_darthpjb.nix (as on alpha-one).
  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [
      intel-compute-runtime # OpenCL NEO runtime (iGPU compute for Ollama/Vulkan)
      intel-media-driver # VA-API hardware video decode
      libva-vdpau-driver # VA-API to VDPAU bridge
      libvdpau-va-gl # VDPAU to VA-API bridge
    ];
  };

  # ── Bootloader ────────────────────────────────────────────────
  # Mirror the assimilator-probe bootstrap image (GRUB EFI removable) so the
  # first nixinate `switch` activates cleanly on the existing ESP. The
  # firmware boots EFI/BOOT/BOOTX64.EFI; a permanent-install bootloader
  # migration (systemd-boot on the NVMe) is a documented follow-up.
  boot.loader.grub = {
    enable = true;
    device = "nodev";
    efiSupport = true;
    efiInstallAsRemovable = true;
    timeoutStyle = "menu";
  };
  boot.loader.efi = {
    canTouchEfiVariables = false;
    efiSysMountPoint = "/boot";
  };
  boot.loader.timeout = 5;
  boot.kernelParams = [
    "console=tty0"
    "console=ttyS0,115200n8"
    "loglevel=7"
  ];

  hardware.enableRedistributableFirmware = true;
}
