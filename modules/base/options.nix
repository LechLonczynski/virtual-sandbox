# The `virtualSandbox.*` options: the settings that the Base and Target modules read.
#
# Nix in IaC terms: an option is a typed variable with a default and a
# description, like a Terraform variable. Values are written in the Sandbox file
# and read by the modules through `config.virtualSandbox`.
#
# Who reads it: anyone adding a setting. A new option goes here and is used by
# another module. Declaring an option changes nothing in the guest by itself.
#
# A Sandbox sets name, user, resources, tools and access, through
# `lib.mkSandbox`. The Target sets target, bootstrap.unit and tailscale.stateDir.
# The rest have defaults and are rarely changed.
{ lib, ... }:
{
  options.virtualSandbox = {
    # Part of the guest hostname, `sandbox-<name>`.
    name = lib.mkOption {
      type = lib.types.str;
      description = "Sandbox name. Used in the guest hostname.";
    };

    # Set by the Target module. microvm is the only value.
    target = lib.mkOption {
      type = lib.types.enum [ "microvm" ];
      default = "microvm";
      description = "Target the Sandbox runs on.";
    };

    # The guest login user. The uid default matches the first macOS user, so
    # folders shared from the Mac keep the same owner.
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

    # Sizes from the Sandbox file. lib/sizing.nix maps them for each Target.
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

    # Tools that mise installs on first use. See mise.nix.
    tools = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = "Agents and CLI tools installed through mise, as tool name to version.";
    };

    # Ways the Mac reaches the Sandbox. Both are on unless a Sandbox file sets one
    # to false. With `tailscale.enable = false` the Sandbox needs no auth key and
    # no fnox entry.
    # HOW-TO: choose how a Sandbox is reached
    #   Set `access.tailscale.enable = false` in the Sandbox file for a local-only
    #   Sandbox, or `access.ssh.enable = false` for a tailnet-only one. Name the
    #   1Password SSH Key item in `access.ssh.key` as `op://<vault>/<item>`; `up`
    #   reads its public key and passes it to the guest at boot. Apply the change
    #   with `down` and `up`.
    access = {
      tailscale.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Join the tailnet with the Bootstrap Secret. Rex over HTTPS and the iPad path need it.";
      };

      ssh = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Run OpenSSH on the Target's network for key-based logins from the Mac. microvm only.";
        };

        key = lib.mkOption {
          type = lib.types.nullOr (lib.types.strMatching "op://[^/]+/[^/]+");
          default = null;
          description = "1Password reference op://<vault>/<item> of the SSH Key item that may log in as the Sandbox user. `up` reads its public key at start.";
        };
      };
    };

    # Guest path of the Workspace, the Mac folder shared into the guest. The Mac
    # path is not set here; the `up` task passes it.
    workspace.mountPoint = lib.mkOption {
      type = lib.types.str;
      default = "/workspace";
      description = "Guest path of the Workspace.";
    };

    # Guest path of the Tool Cache, the disk that keeps mise tools and Tailscale
    # state across `down` and `up`. `destroy` erases it.
    toolCache.mountPoint = lib.mkOption {
      type = lib.types.str;
      default = "/var/cache/sandbox-tools";
      description = "Guest path of the Tool Cache.";
    };

    # Unit that makes the Bootstrap Secret appear. Tailscale waits for it. The
    # microvm Target sets it.
    bootstrap.unit = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Unit that makes the Bootstrap Secret file appear. Tailscale autoconnect orders after it.";
    };

    # Persistent folder for tailscaled state, set by the Target. Null keeps the
    # state on the tmpfs root, so every boot logs in again.
    tailscale.stateDir = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Directory on the Target's persistent storage that holds tailscaled state, so the Sandbox keeps one tailnet node across restarts. Set by the Target; null keeps the state on the ephemeral root.";
    };
  };
}
