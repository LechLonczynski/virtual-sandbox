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
      preStart = ''
        marker=/run/tailscaled-autoconnect.needs-login
        rm -f "$marker"
        while :; do
          state=$(tailscale status --json --peers=false 2>/dev/null | jq -r '.BackendState') || state=NoState
          [[ -z "$state" || "$state" == "NoState" ]] || break
          sleep .5
        done
        case "$state" in NeedsLogin|NeedsMachineAuth|Stopped) touch "$marker" ;; esac
      '';
    };

    # A first tailnet registration can stall: control and DERP connections time out
    # about 20-30 s after login. The cause is unknown, and restarting tailscaled recovers it.
    # Restore boots come up already logged in and skip the restart.
    systemd.services.tailscaled-first-login-restart = {
      description = "Restart tailscaled once after the first tailnet login";
      after = [ "tailscaled-autoconnect.service" ];
      requires = [ "tailscaled-autoconnect.service" ];
      wantedBy = [ "multi-user.target" ];
      unitConfig.ConditionPathExists = "/run/tailscaled-autoconnect.needs-login";
      serviceConfig.Type = "oneshot";
      script = ''
        rm -f /run/tailscaled-autoconnect.needs-login
        systemctl restart tailscaled.service
      '';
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
