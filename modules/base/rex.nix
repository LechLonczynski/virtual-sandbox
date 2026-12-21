# The Rex server and the `rex` command in the guest.
#
# The server runs as a system unit under the Sandbox user, so it starts at boot
# and needs no login. It holds the sessions that Rex panes use, on the socket
# /run/rex/server.sock. The Rex NixOS module (flake input `rex`) defines the
# unit. This file sets its environment and the client.
#
# Who reads it: anyone changing Rex's environment or how `rex` finds its server.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.virtualSandbox;
  toolCache = cfg.toolCache.mountPoint;
in
{
  # `installClient = false` skips the module's own `rex` command. The wrapped
  # one below replaces it.
  services.rex = {
    enable = true;
    installClient = false;
    user = cfg.user.name;
    group = "users";
    # Tailscale Serve publishes Rex on this node's tailnet address,
    # https://sandbox-<name>.<tailnet>.ts.net, on port 443. tailscaled tells Rex
    # who the caller is. The node is tagged, so it has no owner, and Rex needs
    # `tailnetAllowIdentified` to admit identified callers. The tailnet policy
    # decides who may reach port 443. Serve needs tailscaled, and the Rex module
    # asserts it, so both settings follow `access.tailscale.enable`.
    # HOW-TO: change how Rex is reached over the tailnet
    #   Change `httpsPort` here and the `tag:sandbox:443` rule in
    #   docs/tailnet-policy.md together. Both name the same port.
    tailscaleServe = {
      enable = cfg.access.tailscale.enable;
      httpsPort = 443;
    };
    tailnetAllowIdentified = cfg.access.tailscale.enable;
    # HOW-TO: give Rex panes an environment variable
    #   Add `NAME = "value";` to this block. It sets the environment of the Rex
    #   server, and so of the panes it starts. Login shells are not affected; see
    #   `environment.variables` in mise.nix.
    environment = {
      MISE_DATA_DIR = "${toolCache}/mise";
      MISE_CACHE_DIR = "${toolCache}/cache";
      MISE_YES = "1";
      PATH = "${toolCache}/mise/shims:/run/wrappers/bin:/run/current-system/sw/bin";
    };
  };

  # The stock client starts a per-user server over SSH when REX_SERVER is unset.
  # The default keeps every guest `rex` on the system server, while terminals
  # opened by Rex keep the REX_SERVER they set. The Mac's `rex -S ssh://`
  # transport asks the guest `rex` for its server and otherwise starts the login
  # user's personal server under /run/user/<uid>/rex; REX_AUTOSTART=0 is the
  # documented switch that stops that.
  environment.systemPackages = [
    (pkgs.symlinkJoin {
      name = "rex-client";
      paths = [ config.services.rex.package ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = "wrapProgram $out/bin/rex --set-default REX_SERVER /run/rex/server.sock --set-default REX_AUTOSTART 0";
    })
  ];

  # Clears the packages that the Rex module adds to the server's PATH.
  systemd.services.rex.path = lib.mkForce [ ];
}
