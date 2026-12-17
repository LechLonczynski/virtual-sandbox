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
