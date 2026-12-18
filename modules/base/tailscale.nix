# Tailscale in the guest. The tailnet is how the Mac and other devices reach a
# Sandbox, by name. tailscaled is the Tailscale daemon, started by a NixOS unit.
# Nix in IaC terms: a NixOS service is a systemd unit that the module writes for
# you.
#
# The Sandbox logs in with the Bootstrap Secret, an auth key that `up` writes to
# a read-only share and deletes once the guest is reachable. Access is through
# Tailscale SSH (`--ssh` below), so OpenSSH is off.
#
# Who reads it: anyone changing how the Sandbox joins the tailnet or how it is
# reached.
{ config, lib, ... }:
let
  cfg = config.virtualSandbox;
  bootstrapUnits = lib.optionals (cfg.bootstrap.unit != null) [ cfg.bootstrap.unit ];
  stateDir = cfg.tailscale.stateDir;
in
lib.mkMerge [
  {
    # Do not set `authKeyParameters`. The query string it appends breaks plain
    # tskey-auth keys.
    services.tailscale = {
      enable = true;
      authKeyFile = "/run/bootstrap/tailscale-authkey";
      # Login flags: Tailscale SSH serves the shell, the tag is the one that the
      # tailnet policy matches, and the hostname is the node name.
      extraUpFlags = [
        "--ssh"
        "--advertise-tags=tag:sandbox"
        "--hostname=sandbox-${cfg.name}"
      ];
    };

    # Logs the node in with the Bootstrap Secret, and only when that file exists.
    # The preStart waits until tailscaled answers, then writes a marker file if
    # this boot needs a login. The restart guard below reads that marker.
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
    # The marker comes from the autoconnect unit above, so the restart runs only
    # after a login.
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

    # HOW-TO: open a port or trust an interface
    #   Traffic from the tailscale0 interface is accepted on every port, because
    #   that interface is trusted here. Tailnet policy still decides which peers
    #   can connect. To open a port on every interface, add
    #   `networking.firewall.allowedTCPPorts = [ 8080 ];`. To trust another
    #   interface, add its name to the list below.
    networking.firewall.trustedInterfaces = [ "tailscale0" ];

    # OpenSSH is off. Shells come through Tailscale SSH, which serves port 22 on
    # the tailnet address. `up` checks that port to know the guest is ready.
    services.openssh.enable = false;
  }

  # A Target with persistent storage sets `stateDir` (microvm uses the Tool Cache
  # disk). tailscaled keeps its node identity there, so the node survives `down`
  # and `up`. `RequiresMountsFor` stops tailscaled from starting while that disk
  # is missing, so a boot cannot register a new node by accident. No logout runs
  # at shutdown.
  (lib.mkIf (stateDir != null) {
    services.tailscale.extraDaemonFlags = [
      "--state=${stateDir}/tailscaled.state"
      "--statedir=${stateDir}"
    ];

    systemd.services.tailscaled.unitConfig.RequiresMountsFor = [ stateDir ];

    systemd.tmpfiles.rules = [ "d ${stateDir} 0700 root root -" ];
  })
]
