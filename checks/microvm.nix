# Checks for the example Sandbox in templates/client/sandboxes/example.nix, run
# by `nix flake check`.
#   example-microvm: builds the microvm VM runner for the Mac (aarch64-darwin).
#   example-eval: evaluates the example's guest on x86_64-linux and writes its
#   Sandbox data and guest derivation path to a file.
{ self, nixpkgs }:
let
  exampleArgs = import ../templates/client/sandboxes/example.nix;
  example = self.lib.mkSandbox exampleArgs;
in
{
  aarch64-darwin.example-microvm =
    assert nixpkgs.lib.assertMsg (
      example.sandboxes.example.targets == [ "microvm" ]
    ) "example Sandbox must target only microvm";
    example.packages.aarch64-darwin.example-microvm;

  x86_64-linux.example-eval = nixpkgs.legacyPackages.x86_64-linux.writeText "example-eval" (
    builtins.toJSON {
      sandbox = example.sandboxes.example;
      base =
        builtins.unsafeDiscardStringContext
          (nixpkgs.lib.nixosSystem {
            system = "x86_64-linux";
            modules = [
              self.nixosModules.base
              {
                fileSystems."/" = {
                  device = "tmpfs";
                  fsType = "tmpfs";
                };
                boot.loader.grub.enable = false;
                virtualSandbox = {
                  name = "example";
                  inherit (exampleArgs) resources agents;
                };
              }
            ];
          }).config.system.build.toplevel.drvPath;
    }
  );
}
