{ dataDirRoot ? "/bulk-storage/postgres", firewall-interface ? null }:
{ config
, ...
}:
let
  dataDir = "${dataDirRoot}/${config.services.postgresql.package.psqlSchema}";
in
{
  services.prometheus = {
    exporters.postgres = {
      enable = true;
      port = 3110;
    };
  };
  services = {
    postgresql = {
      enable = true;
      enableTCPIP = true;
      inherit dataDir;
      authentication = ''
        local all all trust
        host all all 10.88.127.0/24 trust
      '';
      ensureUsers = [
        {
          name = "litellm";
          ensureDBOwnership = true;
        }
      ];
      ensureDatabases = [
        "litellm"
      ];
    };
  };

  networking.firewall =
    if firewall-interface == null then {
      allowedTCPPorts = [ 5432 ];
    } else {
      interfaces.${firewall-interface}.allowedTCPPorts = [ 5432 ];
    };

  systemd.services.fix-postgres-permissions = {
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      # Make sure that /postgres is owned by/accessible to the postgres user
      mkdir -p "${dataDir}";
      chown postgres:postgres "${dataDir}";
    '';
    requiredBy = [ "postgresql.service" ];
  };

}
