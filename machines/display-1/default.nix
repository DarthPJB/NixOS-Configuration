# D-21: display-1 is display/console-only; it is not an aarch64 builder.
# Packages are added with nix-shell/nix-env via public caches until arm-builder
# is restored. This configuration is frozen as the last working display image.
{ pkgs
, config
, lib
, self
, hostname
, ...
}:
let
  # Two vertically tiled windows: LibreWolf/Grafana above VLC.
  # The display dashboard is the generated "Fleet Overview (display)".
  grafanaDashboardUid = "fleet-cpu-disk-light";
  grafanaDashboardSlug = "fleet-overview-display";
  grafanaUrl = "https://grafana.johnbargman.net/d/${grafanaDashboardUid}/${grafanaDashboardSlug}?kiosk&refresh=30s";

  # Prefetched video collection. Keep the store-path context without using
  # builtins.storePath (which is impure): Nix will treat video-mix as a store
  # dependency and include it in the closure. VLC receives the directory
  # directly and ignores the non-media .sh helper.
  videoPath = builtins.appendContext
    "/nix/store/6vwr7r6ia9l504j51psgapji79k3q0k3-video-mix"
    {
      "/nix/store/6vwr7r6ia9l504j51psgapji79k3q0k3-video-mix" = {
        path = true;
      };
    };

  # One supervised stack: start Grafana, wait for its window, make the next
  # split vertical, then open VLC underneath it.
  displayStack = pkgs.writeShellApplication {
    name = "display-1-grafana-vlc-stack";
    runtimeInputs = [ pkgs.coreutils pkgs.gnugrep pkgs.i3 pkgs.vlc ];
    text = ''
      ${lib.getExe pkgs.librewolf} --new-window "${grafanaUrl}" &
      browser_pid=$!

      for _ in $(${lib.getExe' pkgs.coreutils "seq"} 1 60); do
        if ${lib.getExe' pkgs.i3 "i3-msg"} -t get_tree 2>/dev/null \
          | ${lib.getExe pkgs.gnugrep} -qi librewolf; then
          ${lib.getExe' pkgs.i3 "i3-msg"} split v
          ${lib.getExe pkgs.vlc} "${videoPath}" &
          vlc_pid=$!
          wait "$browser_pid" "$vlc_pid"
          exit 0
        fi
        ${lib.getExe' pkgs.coreutils "sleep"} 1
      done

      echo "LibreWolf window did not appear" >&2
      exit 1
    '';
  };
in
{
  imports = [
    ../../modifier_imports/zram.nix
    ../../modules/enable-wg-topology.nix
    ../../configuration.nix
    #../../environments/hyperland.nix
    ../../environments/i3wm.nix
    #    ../../environments/bargman-greeter.nix
    ../../environments/browsers.nix
  ];
  system.name = "${hostname}";
  fileSystems."/" = {
    device = "/dev/disk/by-label/NIXOS_SD";
    fsType = "ext4";
  };
  sdImage.compressImage = false;
  enableWgTopology.enable = true;

  # Unattended display behaviour for the Grafana window.
  programs.firefox.preferences = {
    "browser.sessionstore.resume_from_crash" = false;
    "browser.tabs.warnOnClose" = false;
    "browser.shell.checkDefaultBrowser" = false;
  };

  # Exactly two windows, stacked vertically by i3: Grafana + VLC.
  systemd.user.services.display-1-stack = {
    enable = true;
    description = "Display stack: LibreWolf Grafana + VLC";
    wantedBy = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    serviceConfig = {
      Type = "simple";
      Restart = "always";
      RestartSec = 5;
      ExecStart = "${displayStack}/bin/display-1-grafana-vlc-stack";
      PassEnvironment = "DISPLAY XAUTHORITY";
    };
  };
  # Keep a terminal available manually, but do not autostart a third window.
  systemd.user.services.terminal =
    let
      config_file = pkgs.writeText "theme.toml" ''
        [colors.primary]
        background = '#000000'
        foreground = '#b6b6b6'

        # Normal colors
        [colors.normal]
        black   = '#000000'
        red     = '#990000'
        green   = '#00a600'
        yellow  = '#999900'
        blue    = '#0000b2'
        magenta = '#b200b2'
        cyan    = '#00a6b2'
        white   = '#bfbfbf'

        # Bright colors
        [colors.bright]
        black   = '#666666'
        red     = '#e50000'
        green   = '#00d900'
        yellow  = '#e5e500'
        blue    = '#0000ff'
        magenta = '#e500e5'
        cyan    = '#00e5e5'
        white   = '#e5e5e5'
      '';
    in
    {
      enable = false;
      description = "terminal (manual; disabled for two-window layout)";
      wantedBy = lib.mkForce [ ];
      serviceConfig = {
        Restart = "always";
        ExecStart = ''
          ${lib.getExe pkgs.alacritty} --config-file ${config_file} -e "${lib.getExe pkgs.bottom}"
        '';
        PassEnvironment = "DISPLAY XAUTHORITY";
      };
    };
  hardware = {
    enableRedistributableFirmware = true;
    raspberry-pi."4" = {
      apply-overlays-dtmerge.enable = true;
      fkms-3d.enable = true;
    };
    deviceTree = {
      enable = true;
    };
  };
  nixpkgs.overlays = [
    (final: super: {
      makeModulesClosure = x: super.makeModulesClosure (x // { allowMissing = true; });
    })
  ];
  boot = {
    initrd.kernelModules = [
      "vc4"
      "snd_bcm2835"
    ];
    #  supportedFilesystems.zfs = lib.mkForce false;
    #  kernelPackages = pkgs.linuxPackages_rpi4;
    kernelParams = [
      "video=HDMI-A-1:1920x1080@60"
      "console=ttyS1,115200n8"
      "cma=128M"
    ];
    extraModprobeConfig = ''
      options snd_bcm2835 enable_headphones=1 enable_hdmi=1
    '';
    loader = {
      grub.enable = false;
      generic-extlinux-compatible.enable = true;
    };
  };

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  swapDevices = [
    {
      device = "/swapfile";
      size = 1024;
    }
  ];
  services.openssh.enable = true;
  networking = {
    interfaces."wlan0".useDHCP = true;
    wireless = {
      interfaces = [ "wlan0" ];
      enable = true;
    };
  };

  # SD-card display Pi — no SMART-capable disks (deploy failed on smartd exit 17)
  services.smartd.enable = lib.mkForce false;
  services.prometheus.exporters.smartctl.enable = lib.mkForce false;
}
