{ microvm, nixpkgs }:
{ config, lib, ... }:
let
  cfg = config.virtualSandbox;
  sizing = (import ../../../lib/sizing.nix).microvm cfg.resources;
  hash = builtins.hashString "sha256" cfg.name;
  macBytes = builtins.genList (i: builtins.substring (2 * i) 2 hash) 5;
in
{
  imports = [ microvm.nixosModules.microvm ];

  virtualSandbox = {
    target = "microvm";
    bootstrap.unit = "run-bootstrap.mount";
    tailscale.stateDir = "${cfg.toolCache.mountPoint}/tailscale";
  };

  microvm = {
    hypervisor = "vfkit";
    vmHostPackages = nixpkgs.legacyPackages.aarch64-darwin;
    socket = null;
    shares = [ ];
    volumes = [ ];
    inherit (sizing) vcpu mem;
    interfaces = [
      {
        type = "user";
        id = "usernet";
        mac = lib.concatStringsSep ":" ([ "02" ] ++ macBytes);
      }
    ];
  };

  fileSystems = {
    ${cfg.workspace.mountPoint} = {
      device = "workspace";
      fsType = "virtiofs";
    };

    "/run/bootstrap" = {
      device = "bootstrap";
      fsType = "virtiofs";
      options = [
        "ro"
        "nofail"
      ];
    };

    ${cfg.toolCache.mountPoint} = {
      device = "/dev/vdb";
      fsType = "ext4";
      autoFormat = true;
      options = [
        "nofail"
        "x-systemd.before=systemd-tmpfiles-setup.service"
      ];
    };
  };
}
