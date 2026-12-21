# Base: the NixOS settings that every Sandbox gets, whatever its Target.
#
# Nix in IaC terms: a module is a file that sets options and imports other
# modules, like an Ansible role or a Terraform module. `config` is the merged
# result of all modules, like a plan with every file applied. The build turns
# these settings into the guest's files, users, packages and services, and the
# guest boots that result.
#
# Who reads it: anyone changing what every Sandbox has installed, runs or can
# reach. Per-Sandbox values come from `virtualSandbox.*` (options.nix). Target
# hardware and disks live in modules/targets/.
{ config, pkgs, ... }:
let
  cfg = config.virtualSandbox;
in
{
  imports = [
    ./options.nix
    ./mise.nix
    ./tailscale.nix
    ./ssh.nix
    ./rex.nix
  ];

  # Users exist only as declared here. Edits made to accounts on the guest are
  # lost on the next rebuild.
  users.mutableUsers = false;
  users.allowNoPasswordLogin = true;

  # HOW-TO: change the guest user
  #   The name and uid come from `virtualSandbox.user` (options.nix), which the
  #   Sandbox file sets. The default uid matches the first macOS user, so folders
  #   shared from the Mac keep their owner. Members of `wheel` get sudo without a
  #   password (below).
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

  # HOW-TO: add a binary to the guest
  #   Add the package name to this list. `pkgs.<name>` is a package from the
  #   nixpkgs catalog, searchable at search.nixos.org/packages. The list works
  #   like `apt install`: the binary is on the PATH of every shell after `down`
  #   and `up`. `with pkgs;` lets each entry be a bare package name.
  environment.systemPackages = with pkgs; [
    git
    gh
    azure-cli
    mise
    curl
    jq
  ];

  # mise installs prebuilt Linux binaries. They expect a standard dynamic loader,
  # which NixOS does not provide. nix-ld supplies one.
  programs.nix-ld.enable = true;

  # The guest name matches the tailnet node, and the `sandbox-<name>` SSH alias
  # that `up` writes on the Mac for both the tailnet and the local SSH path.
  networking.hostName = "sandbox-${cfg.name}";
  networking.useNetworkd = true;

  # HOW-TO: change networking
  #   The guest uses systemd-networkd. The network below takes an address by DHCP
  #   on any interface named `en*` or `eth*`. The microvm Target gives the guest
  #   one NAT interface. Edit this block to change addresses or routes, or the
  #   interface names it matches.
  systemd.network.enable = true;
  systemd.network.networks."10-uplink" = {
    matchConfig.Name = [
      "en*"
      "eth*"
    ];
    networkConfig.DHCP = "yes";
    # The Mac's DHCP server records a lease under this client identifier. With
    # `mac`, the record carries the guest's MAC, which is the address that `up`
    # looks up in the lease file to find the guest.
    dhcpV4Config.ClientIdentifier = "mac";
  };

  # HOW-TO: open a port or trust an interface
  #   To open a port on every interface, add
  #   `networking.firewall.allowedTCPPorts = [ 8080 ];` here. OpenSSH opens port
  #   22 itself when `access.ssh` is on, and tailscale.nix trusts the tailscale0
  #   interface when `access.tailscale` is on. To trust another interface, add
  #   `networking.firewall.trustedInterfaces = [ "<name>" ];` here.

  # Creates the mount points for the Workspace and the Tool Cache, owned by the
  # Sandbox user. The Tool Cache mount is ordered before these rules (microvm).
  systemd.tmpfiles.rules = [
    "d ${cfg.workspace.mountPoint} 0755 ${cfg.user.name} users -"
    "d ${cfg.toolCache.mountPoint} 0755 ${cfg.user.name} users -"
  ];

  # HOW-TO: add a systemd unit or timer
  #   A unit is a service the guest runs, like a unit file written for you. Add a
  #   `systemd.services.<name>` block here, for example:
  #     systemd.services.my-job = {
  #       description = "My job";
  #       serviceConfig.ExecStart = "${pkgs.coreutils}/bin/date";
  #     };
  #   A timer needs a `systemd.timers.<name>` block with
  #   `wantedBy = [ "timers.target" ];`, a `timerConfig.OnCalendar` value, and a
  #   service of the same name.
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # The NixOS release this guest's state was first created for. Keep it
  # unchanged: changing it does not upgrade NixOS.
  system.stateVersion = "26.05";
}
