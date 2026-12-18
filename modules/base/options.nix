{ lib, ... }:
{
  options.virtualSandbox = {
    name = lib.mkOption {
      type = lib.types.str;
      description = "Sandbox name. Used in the guest hostname.";
    };

    target = lib.mkOption {
      type = lib.types.enum [ "microvm" ];
      default = "microvm";
      description = "Target the Sandbox runs on.";
    };

    user = {
      name = lib.mkOption {
        type = lib.types.str;
        default = "sandbox";
        description = "Login user of the Sandbox.";
      };

      uid = lib.mkOption {
        type = lib.types.int;
        default = 501;
        description = "UID of the Sandbox user. Matches the first macOS user so virtiofs ownership lines up.";
      };
    };

    resources = {
      vcpu = lib.mkOption {
        type = lib.types.int;
        default = 2;
        description = "Number of virtual CPUs.";
      };

      memoryGiB = lib.mkOption {
        type = lib.types.int;
        default = 4;
        description = "Memory in GiB.";
      };

      diskGiB = lib.mkOption {
        type = lib.types.int;
        default = 20;
        description = "Tool Cache size in GiB.";
      };
    };

    agents = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = "Agent tools installed through mise, as tool name to version.";
    };

    workspace.mountPoint = lib.mkOption {
      type = lib.types.str;
      default = "/workspace";
      description = "Guest path of the Workspace.";
    };

    toolCache.mountPoint = lib.mkOption {
      type = lib.types.str;
      default = "/var/cache/sandbox-tools";
      description = "Guest path of the Tool Cache.";
    };

    bootstrap.unit = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Unit that makes the Bootstrap Secret file appear. Tailscale autoconnect orders after it.";
    };

    tailscale.stateDir = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Directory on the Target's persistent storage that holds tailscaled state, so the Sandbox keeps one tailnet node across restarts. Set by the Target; null keeps the state on the ephemeral root.";
    };
  };
}
