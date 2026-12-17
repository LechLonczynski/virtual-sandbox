{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.virtualSandbox;
  bootstrapUnits = lib.optionals (cfg.bootstrap.unit != null) [ cfg.bootstrap.unit ];
in
{
  services.tailscale = {
    enable = true;
    authKeyFile = "/run/bootstrap/tailscale-authkey";
    authKeyParameters = {
      ephemeral = true;
      preauthorized = true;
    };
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

  systemd.services.tailscale-logout = {
    after = [ "tailscaled.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.coreutils}/bin/true";
      ExecStop = "${config.services.tailscale.package}/bin/tailscale logout";
    };
  };

  networking.firewall.trustedInterfaces = [ "tailscale0" ];

  services.openssh.enable = false;
}
