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
  services.rex = {
    enable = true;
    installClient = false;
    user = cfg.user.name;
    group = "users";
    environment = {
      MISE_DATA_DIR = "${toolCache}/mise";
      MISE_CACHE_DIR = "${toolCache}/cache";
      MISE_YES = "1";
      PATH = "${toolCache}/mise/shims:/run/wrappers/bin:/run/current-system/sw/bin";
    };
  };

  # The stock client starts a per-user server over SSH when REX_SERVER is unset.
  # The default keeps every guest `rex` on the system server, while terminals
  # opened by Rex keep the REX_SERVER they set.
  environment.systemPackages = [
    (pkgs.symlinkJoin {
      name = "rex-client";
      paths = [ config.services.rex.package ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = "wrapProgram $out/bin/rex --set-default REX_SERVER /run/rex/server.sock";
    })
  ];

  systemd.services.rex.path = lib.mkForce [ ];
}
