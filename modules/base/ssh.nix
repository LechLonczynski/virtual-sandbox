# OpenSSH in the guest, on the network the Target provides. The Mac reaches it
# at the guest's address on that network, with a key held in 1Password. Tailscale
# SSH, which serves the tailnet path, is set in tailscale.nix.
#
# Nix in IaC terms: `services.openssh` is a NixOS service, a systemd unit and its
# sshd_config, written by the module from the options below.
#
# Who reads it: anyone changing how the Mac logs in over the local network.
{ config, lib, ... }:
let
  cfg = config.virtualSandbox;
  ssh = cfg.access.ssh;
in
{
  assertions = [
    {
      assertion = cfg.access.tailscale.enable || ssh.enable;
      message = "virtualSandbox.access: enable tailscale, ssh or both; a Sandbox with neither cannot be reached";
    }
    {
      assertion = !ssh.enable || ssh.authorizedKeys != [ ];
      message = "virtualSandbox.access.ssh.authorizedKeys: list at least one public key, or set access.ssh.enable = false";
    }
    {
      assertion = !ssh.enable || cfg.target == "microvm";
      message = "virtualSandbox.access.ssh needs a Target whose network the Mac can reach; only microvm does";
    }
  ];

  # Public keys are the only way in. The root filesystem is ephemeral, so the host
  # key is new on every boot, and `up` turns host-key checking off for the alias.
  # `openFirewall` (the default) opens port 22 on every interface.
  services.openssh = {
    enable = ssh.enable;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
    hostKeys = [
      {
        path = "/etc/ssh/ssh_host_ed25519_key";
        type = "ed25519";
      }
    ];
  };

  users.users.${cfg.user.name}.openssh.authorizedKeys.keys = lib.mkIf ssh.enable ssh.authorizedKeys;
}
