## --------------- LOCAL NAS aka data-storage ---------------
{ config
, pkgs
, lib
, hostname
, ...
}:
{
  # MinIO is marked insecure (abandoned upstream, multiple CVEs).
  # Required for S3-compatible storage on the local network.
  nixpkgs.config.permittedInsecurePackages = [
    "minio-2025-10-15T17-29-55Z"
  ];

  imports = [
    # ../../configuration.nix — already in commonModules (flake.nix), do not duplicate
    ../../server_services/git-ssh.nix
    ./hardware-configuration.nix
    ../../modules/enable-wg-topology.nix
    ../../modifier_imports/zram.nix
    ../../modifier_imports/zfs.nix
    (import ../../server_services/postgres.nix { })
    (import ../../services/prometheus.nix {
      fqdn = "johnbargman.net";
      listen-addr = "10.88.127.3";
    })
    ../../server_services/minio-insecure.nix
    ../../server_services/gitea.nix
    ../../environments/neovim.nix
    ../../environments/emacs.nix
    ../../environments/sshd.nix
  ];

  enableWgTopology.enable = true;

  # Tailscale: direct access to hyperhyper and other Tailscale nodes
  secrix.services.tailscaled.secrets.auth-key.encrypted.file =
    ../../secrets/tailscale_auth_key;
  services.tailscale = {
    enable = true;
    authKeyFile = config.secrix.services.tailscaled.secrets.auth-key.decrypted.path;
  };

  networking.useDHCP = false;
  networking.interfaces.enp0s31f6.useDHCP = true;
  networking.interfaces.wlp4s0.useDHCP = true;

  # Use the systemd-boot EFI boot loader.
  boot.loader.systemd-boot.enable = true;
  boot.kernel.sysctl = {
    "fs.inotify.max_user_watches" = "1048576"; # 128 times the default 8192
  };
  boot.zfs.forceImportRoot = lib.mkForce true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.supportedFilesystems = [ "zfs" ];
  boot.zfs.extraPools = [
    "archive"
    "bulk-storage"
  ];

  # SLOG: Former swap partition (sdd2) added as ZFS intent log device for
  # bulk-storage. This decouples sync writes from the slow raidz1 SMR drives.
  # Added imperatively: zpool add -f bulk-storage log /dev/sdd2
  # Swap is zram-only (31G). Verify with: zpool status bulk-storage
  services.zfs = {
    autoScrub.enable = true;
    trim.enable = true;
    autoSnapshot = {
      flags = "-k -p --utc";
      enable = true;
    };
  };
  systemd.mounts = [
    {
      #depends = [ "/archive" "/bulk-storage" ];
      what = "/archive/general";
      where = "/bulk-storage/NAS-ARCHIVE/ARCHIVE";
      options = "bind";
      after = [
        "systemd-tmpfiles-setup.service"
        "zfs-mount.service"
      ];
      wantedBy = [ "multi-user.target" ];
    }
    {
      #depends = [ "/archive" "/bulk-storage"];
      what = "/archive/astral";
      where = "/bulk-storage/NAS-ARCHIVE/remote.worker/Astralship Master Archive/ARCHIVE";
      options = "bind";
      after = [
        "systemd-tmpfiles-setup.service"
        "zfs-mount.service"
      ];
      wantedBy = [ "multi-user.target" ];
    }
    {
      #depends = [ "/archive" "/bulk-storage"];
      what = "/archive/personal";
      where = "/bulk-storage/NAS-ARCHIVE/remote.worker/88/88-FS-V2/ARCHIVE";
      options = "bind";
      after = [
        "systemd-tmpfiles-setup.service"
        "zfs-mount.service"
      ];
      wantedBy = [ "multi-user.target" ];
    }
  ];
  nix.gc.automatic = lib.mkForce false; # Never collect this nix-store and it's cache.
  networking.hostId = "d5710c9a";
  time.timeZone = "Etc/UTC";

  environment.systemPackages = [ pkgs.networkmanagerapplet ];

}
