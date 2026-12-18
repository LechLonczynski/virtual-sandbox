# The microvm Target: runs a Sandbox as a VM on the Mac, under vfkit, the tool
# that drives Apple's Virtualization framework. microvm.nix builds the VM runner
# from this module.
#
# Nix in IaC terms: a Target is the platform a Sandbox runs on, like a cloud
# provider for a Terraform module. Base reads the options this file sets and
# does not check which Target runs it.
#
# The Mac side is the `up` task in templates/client/.mise/tasks. It builds this
# runner with `nix build`, then adds the host paths as runtime arguments: the
# Workspace folder, the Bootstrap Secret folder and the Tool Cache image. The
# guest's /nix/store is a read-only disk that microvm.nix builds.
#
# Who reads it: anyone changing VM hardware, guest mounts or networking.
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

  # Tells Base which Target this is, and sets the two seams that Base reads: the
  # unit that makes the Bootstrap Secret appear, and a folder for tailscaled
  # state on the Tool Cache disk.
  virtualSandbox = {
    target = "microvm";
    bootstrap.unit = "run-bootstrap.mount";
    tailscale.stateDir = "${cfg.toolCache.mountPoint}/tailscale";
  };

  # HOW-TO: change CPU, memory or disk
  #   Edit `resources` in the Sandbox file, not here. lib/sizing.nix turns them
  #   into `vcpu` and `mem` (MiB). Those apply on the next `up`. The Tool Cache
  #   size applies only when `up` creates the image, so a new size needs
  #   `destroy` first.
  microvm = {
    hypervisor = "vfkit";
    vmHostPackages = nixpkgs.legacyPackages.aarch64-darwin;
    socket = null;
    shares = [ ];
    volumes = [ ];
    inherit (sizing) vcpu mem;
    # One NAT interface, the kind vfkit provides. The MAC address comes from the
    # Sandbox name, so it stays the same across rebuilds and differs between
    # Sandboxes. The leading 02 marks a locally administered address.
    interfaces = [
      {
        type = "user";
        id = "usernet";
        mac = lib.concatStringsSep ":" ([ "02" ] ++ macBytes);
      }
    ];
  };

  # HOW-TO: add a host folder share
  #   Two places. Here: a `fileSystems` entry whose `device` is the share's tag
  #   and whose key is the guest path. In the `up` task: a
  #   `--device virtio-fs,sharedDir=<Mac path>,mountTag=<tag>` argument, with the
  #   same tag. Mac paths stay out of the guest system: `up` passes them to
  #   vfkit at run time (the Workspace path comes from the Sandbox file).
  fileSystems = {
    ${cfg.workspace.mountPoint} = {
      device = "workspace";
      fsType = "virtiofs";
    };

    # The Bootstrap Secret. `up` writes the Tailscale auth key into this share's
    # folder, and deletes the folder once the guest is reachable. vfkit cannot
    # make a share read-only, so `ro` is enforced in the guest. `nofail` lets
    # boot continue without the share.
    "/run/bootstrap" = {
      device = "bootstrap";
      fsType = "virtiofs";
      options = [
        "ro"
        "nofail"
      ];
    };

    # The Tool Cache: a second virtual disk, the image that `up` creates in the
    # state folder. autoFormat builds an ext4 filesystem when the disk has none.
    # The mount is ordered before the tmpfiles rules in Base. `nofail` lets boot
    # continue without it.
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
