# Flake entry point of the virtual-sandbox framework.
#
# Nix in IaC terms: a flake is a versioned repository with declared inputs and
# outputs. Inputs are the other flakes it builds on, like Terraform providers
# and modules. `flake.lock` pins each input to a revision, like a Terraform lock
# file. Outputs are what this flake offers to others.
#
# Who reads it: framework maintainers. A Client repo consumes the outputs and
# sets only its `virtual-sandbox` input URL.
{
  description = "Virtual sandbox framework: Base, Sandbox and Target layers for NixOS guests";

  # Inputs:
  #   nixpkgs: the package catalog (search.nixos.org) and the NixOS modules.
  #   microvm: builds the VM runner for the microvm Target.
  #   rex: the Rex server and client, from the vendor's tarball.
  # `follows` makes microvm and rex use the same nixpkgs as this flake.
  #
  # HOW-TO: update inputs
  #   Run `nix flake update` to move every input to its newest revision, then
  #   run `nix flake check`. This is like `terraform init -upgrade`. To return to
  #   the pinned revisions, run `git checkout flake.lock`.
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    microvm = {
      url = "github:microvm-nix/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    rex = {
      url = "https://pkgs.superlogical.com/rex/nix/stable.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  # Outputs:
  #   nixosModules: `base` for every Sandbox, `target-microvm` for the microvm Target.
  #   lib.mkSandbox: turns a Sandbox definition into guest systems and Sandbox data.
  #   templates.client: the starter Client repo, used by `nix flake init -t`.
  #   packages.client-tasks: the Mac-side Sandbox tasks as one package, see tasks/.
  #   apps: `up`, `down`, `destroy` and `status`, run by a Client repo with `nix run`.
  #   formatter: nixfmt, used by `nix fmt` (aarch64-darwin only).
  #   checks: run by `nix flake check`.
  outputs =
    {
      self,
      nixpkgs,
      microvm,
      rex,
      ...
    }:
    {
      nixosModules = {
        base = {
          imports = [
            ./modules/base/default.nix
            rex.nixosModules.default
          ];
        };

        target-microvm = import ./modules/targets/microvm {
          inherit microvm nixpkgs;
        };
      };

      lib = import ./lib {
        inherit self nixpkgs microvm;
      };

      templates = {
        client = {
          path = ./templates/client;
          description = "Private Client repository with Sandbox definitions";
        };
        default = self.templates.client;
      };

      packages.aarch64-darwin.client-tasks = import ./tasks {
        pkgs = nixpkgs.legacyPackages.aarch64-darwin;
      };

      apps.aarch64-darwin = nixpkgs.lib.genAttrs [ "up" "down" "destroy" "status" ] (task: {
        type = "app";
        program = "${self.packages.aarch64-darwin.client-tasks}/bin/${task}";
        meta.description = "Sandbox task ${task}, run from a Client repo via mise";
      });

      formatter.aarch64-darwin = nixpkgs.legacyPackages.aarch64-darwin.nixfmt-rfc-style;

      checks = nixpkgs.lib.recursiveUpdate (import ./checks/base.nix {
        inherit nixpkgs;
        base = self.nixosModules.base;
      }) (import ./checks/microvm.nix { inherit self nixpkgs; });
    };
}
