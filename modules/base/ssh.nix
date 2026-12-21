# OpenSSH in the guest, on the network the Target provides. The Mac reaches it
# at the guest's address on that network, with a key held in 1Password, named in
# the Sandbox file. Tailscale SSH, which serves the tailnet path, is set in
# tailscale.nix.
#
# Nix in IaC terms: `services.openssh` is a NixOS service, a systemd unit and its
# sshd_config, written by the module from the options below.
#
# Who reads it: anyone changing how the Mac logs in over the local network.
{ config, lib, ... }:
let
  cfg = config.virtualSandbox;
  ssh = cfg.access.ssh;
  bootstrapUnits = lib.optionals (cfg.bootstrap.unit != null) [ cfg.bootstrap.unit ];
in
{
  assertions = [
    {
      assertion = cfg.access.tailscale.enable || ssh.enable;
      message = "virtualSandbox.access: enable tailscale, ssh or both; a Sandbox with neither cannot be reached";
    }
    {
      assertion = !ssh.enable || ssh.key != null;
      message = "virtualSandbox.access.ssh.key: name the 1Password SSH Key item as op://<vault>/<item>, or set access.ssh.enable = false";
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
    # sshd also reads this file, on top of the user's `~/.ssh/authorized_keys`.
    authorizedKeysFiles = [ "/run/sandbox-ssh/authorized_keys.d/%u" ];
  };

  # `up` reads the public key from 1Password and writes it into the Bootstrap
  # share. This unit copies it to `/run` before sshd starts, because `up` deletes
  # the share's folder once SSH answers. `/run` is rebuilt on each boot, so every
  # `up` brings the key again.
  systemd.services.sandbox-ssh-key = lib.mkIf ssh.enable {
    description = "Install the Sandbox SSH public key from the Bootstrap share";
    wantedBy = [ "sshd.service" ];
    before = [ "sshd.service" ];
    after = bootstrapUnits;
    wants = bootstrapUnits;
    requires = bootstrapUnits;
    unitConfig.ConditionPathExists = "/run/bootstrap/ssh-authorized-keys";
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = "install -D -m 0644 -o root -g root /run/bootstrap/ssh-authorized-keys /run/sandbox-ssh/authorized_keys.d/${cfg.user.name}";
  };
}
