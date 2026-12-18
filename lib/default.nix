# mkSandbox: the function a Client calls once for each Sandbox. It takes a
# Sandbox definition from `sandboxes/*.nix` and returns the outputs for it.
#
# Nix in IaC terms: this file is a function, a block that takes inputs and
# returns a value. `let ... in` names local values for the block after `in`,
# like locals in a Terraform module.
#
# Who reads it: framework maintainers. Clients only call it.
#
# For a Sandbox named `example` it returns:
#   nixosConfigurations."example-microvm": the NixOS system for the guest.
#   packages.aarch64-darwin."example-microvm": the VM runner that `up` builds.
#   sandboxes.example: plain data that the mise tasks read (hostname, user, sizes).
{
  self,
  nixpkgs,
  microvm,
}:
let
  sizing = import ./sizing.nix;
in
{
  # HOW-TO: add a Sandbox
  #   Each Sandbox is one file in the Client repo's `sandboxes/` folder. The file
  #   calls this function with its values. Start from `sandboxes/example.nix`.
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
      # The Targets a Sandbox can run on. The guest is aarch64-linux, the Linux
      # architecture that matches Apple Silicon, so the VM runs natively.
      #
      # HOW-TO: add a Target
      #   Add an entry with its guest `system` and its module from
      #   modules/targets/. The `nixosConfigurations` and `packages` outputs
      #   below name only the microvm Target, so a second Target also needs its
      #   own entries there.
      targets = {
        microvm = {
          system = "aarch64-linux";
          module = self.nixosModules.target-microvm;
        };
      };

      # Base, then the Target, then the Sandbox's own values, then the extra
      # modules from the Sandbox file.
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
    # Fails evaluation when a Sandbox has no Workspace path.
    assert nixpkgs.lib.assertMsg (workspace ? localPath) "mkSandbox: workspace.localPath is required";
    {
      nixosConfigurations."${name}-microvm" = system;

      packages.aarch64-darwin."${name}-microvm" = system.config.microvm.declaredRunner;

      # Plain data read by the mise tasks. No NixOS options are involved.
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
