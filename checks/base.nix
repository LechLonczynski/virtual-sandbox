# Checks for the Base modules, run by `nix flake check`. Each check builds a
# NixOS system from `base` with a tmpfs root and no bootloader, so a broken Base
# fails the check. It runs for aarch64-linux (the guest's system) and for
# x86_64-linux. `base-local` is the same guest with the tailnet switch off.
{ nixpkgs, base }:
let
  toplevel =
    system: extra:
    (nixpkgs.lib.nixosSystem {
      inherit system;
      modules = [
        base
        {
          fileSystems."/" = {
            device = "tmpfs";
            fsType = "tmpfs";
          };
          boot.loader.grub.enable = false;
          virtualSandbox = {
            name = "check";
            access.ssh.authorizedKeys = [ "ssh-ed25519 AAAA check" ];
          };
        }
        extra
      ];
    }).config.system.build.toplevel;
in
{
  aarch64-darwin.base = toplevel "aarch64-linux" { };
  x86_64-linux.base = toplevel "x86_64-linux" { };
  aarch64-darwin.base-local = toplevel "aarch64-linux" {
    virtualSandbox.access.tailscale.enable = false;
  };
}
