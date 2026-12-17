{
  self,
  nixpkgs,
  microvm,
}:
let
  sizing = import ./sizing.nix;
in
{
  mkSandbox =
    {
      name,
      modules ? [ ],
      resources,
      agents ? { },
      user ? { },
      workspace,
    }:
    let
      targets = {
        microvm = {
          system = "aarch64-linux";
          module = self.nixosModules.target-microvm;
        };
      };

      system = nixpkgs.lib.nixosSystem {
        system = targets.microvm.system;
        modules = [
          self.nixosModules.base
          targets.microvm.module
          {
            virtualSandbox = {
              inherit name agents resources;
              inherit user;
            };
          }
        ]
        ++ modules;
      };
    in
    assert nixpkgs.lib.assertMsg (workspace ? localPath) "mkSandbox: workspace.localPath is required";
    {
      nixosConfigurations."${name}-microvm" = system;

      packages.aarch64-darwin."${name}-microvm" = system.config.microvm.declaredRunner;

      sandboxes.${name} = {
        inherit name;
        hostname = "sandbox-${name}";
        user = system.config.virtualSandbox.user.name;
        workspace.localPath = workspace.localPath;
        targets = builtins.attrNames targets;
        microvm.toolCacheSizeGiB = (sizing.microvm resources).toolCacheSizeGiB;
      };
    };
}
