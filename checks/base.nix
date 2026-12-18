# Checks for the Base modules, run by `nix flake check`. Each check builds a
# NixOS system from `base` with a tmpfs root and no bootloader, so a broken Base
# fails the check. It runs for aarch64-linux (the guest's system) and for
# x86_64-linux.
{ nixpkgs, base }:
let
  toplevel =
    system:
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
          virtualSandbox.name = "check";
        }
      ];
    }).config.system.build.toplevel;
in
{
  aarch64-darwin.base = toplevel "aarch64-linux";
  x86_64-linux.base = toplevel "x86_64-linux";
}
