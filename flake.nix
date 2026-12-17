{
  description = "Virtual sandbox framework: Base, Sandbox and Target layers for NixOS guests";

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

      formatter.aarch64-darwin = nixpkgs.legacyPackages.aarch64-darwin.nixfmt-rfc-style;

      checks = nixpkgs.lib.recursiveUpdate (import ./checks/base.nix {
        inherit nixpkgs;
        base = self.nixosModules.base;
      }) (import ./checks/microvm.nix { inherit self nixpkgs; });
    };
}
