{ config, pkgs, ... }:
let
  cfg = config.virtualSandbox;
in
{
  imports = [
    ./options.nix
    ./mise.nix
    ./tailscale.nix
    ./rex.nix
  ];

  users.mutableUsers = false;
  users.allowNoPasswordLogin = true;

  users.users.${cfg.user.name} = {
    isSystemUser = true;
    group = "users";
    createHome = true;
    home = "/home/${cfg.user.name}";
    useDefaultShell = true;
    uid = cfg.user.uid;
    extraGroups = [ "wheel" ];
  };

  security.sudo.wheelNeedsPassword = false;

  environment.systemPackages = with pkgs; [
    git
    gh
    azure-cli
    mise
    curl
    jq
  ];

  programs.nix-ld.enable = true;

  networking.hostName = "sandbox-${cfg.name}";
  networking.useNetworkd = true;

  systemd.network.enable = true;
  systemd.network.networks."10-uplink" = {
    matchConfig.Name = [
      "en*"
      "eth*"
    ];
    networkConfig.DHCP = "yes";
  };

  systemd.tmpfiles.rules = [
    "d ${cfg.workspace.mountPoint} 0755 ${cfg.user.name} users -"
    "d ${cfg.toolCache.mountPoint} 0755 ${cfg.user.name} users -"
  ];

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  system.stateVersion = "26.05";
}
