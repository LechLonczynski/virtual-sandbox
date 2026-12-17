{ config, lib, ... }:
let
  cfg = config.virtualSandbox;
  toolCache = cfg.toolCache.mountPoint;
in
{
  services.rex = {
    enable = true;
    user = cfg.user.name;
    group = "users";
    environment = {
      MISE_DATA_DIR = "${toolCache}/mise";
      MISE_CACHE_DIR = "${toolCache}/cache";
      MISE_YES = "1";
      PATH = "${toolCache}/mise/shims:/run/wrappers/bin:/run/current-system/sw/bin";
    };
  };

  systemd.services.rex.path = lib.mkForce [ ];
}
