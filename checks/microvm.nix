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
