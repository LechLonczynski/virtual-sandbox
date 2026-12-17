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
      rex,
      ...
    }:
    {
      nixosModules.base = {
        imports = [
          ./modules/base/default.nix
          rex.nixosModules.default
        ];
      };

      formatter.aarch64-darwin = nixpkgs.legacyPackages.aarch64-darwin.nixfmt-rfc-style;

      checks = import ./checks/base.nix {
        inherit nixpkgs;
        base = self.nixosModules.base;
      };
    };
}
