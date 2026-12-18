{ config, lib, ... }:
let
  cfg = config.virtualSandbox;
  bootstrapUnits = lib.optionals (cfg.bootstrap.unit != null) [ cfg.bootstrap.unit ];
  stateDir = cfg.tailscale.stateDir;
in
lib.mkMerge [
  {
    services.tailscale = {
      enable = true;
      authKeyFile = "/run/bootstrap/tailscale-authkey";
      extraUpFlags = [
        "--ssh"
        "--advertise-tags=tag:sandbox"
        "--hostname=sandbox-${cfg.name}"
      ];
    };

    systemd.services.tailscaled-autoconnect = {
      unitConfig.ConditionPathExists = "/run/bootstrap/tailscale-authkey";
      after = bootstrapUnits;
      wants = bootstrapUnits;
      requires = bootstrapUnits;
    };

    networking.firewall.trustedInterfaces = [ "tailscale0" ];

    services.openssh.enable = false;
  }

  (lib.mkIf (stateDir != null) {
    services.tailscale.extraDaemonFlags = [
      "--state=${stateDir}/tailscaled.state"
      "--statedir=${stateDir}"
    ];

    systemd.services.tailscaled.unitConfig.RequiresMountsFor = [ stateDir ];

    systemd.tmpfiles.rules = [ "d ${stateDir} 0700 root root -" ];
  })
]
