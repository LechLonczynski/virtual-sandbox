# Prerequisites

Phase 1 runs Sandboxes as aarch64-linux microVMs on an Apple Silicon Mac. Install the following on the Mac before running `mise run up`. For step-by-step instructions, see [SETUP.md](../SETUP.md).

## Hardware and OS

- Apple Silicon Mac (aarch64-darwin).
- macOS with Rosetta available. Install it if missing:

  ```sh
  softwareupdate --install-rosetta --agree-to-license
  ```

## Nix and nix-darwin

1. Install Nix with flakes enabled.
2. Install nix-darwin and manage the Mac configuration with it.
3. Enable the `nix-rosetta-builder` module (`github:cpick/nix-rosetta-builder`) in the nix-darwin configuration. It provides:
   - an aarch64-linux builder, native on the Mac. Phase 1 needs only this;
   - an x86_64-linux builder through Rosetta. Phase 2 (Azure) needs it, Phase 1 does not.

The microVM hypervisor, vfkit, comes from nixpkgs through the runner built by the Client flake. It does not need a separate install.

## Tools

- **mise**: install on the Mac and activate it in your shell, following the mise documentation.
- **fnox** through mise, installed globally:

  ```sh
  mise use -g fnox
  ```

- **1Password app and `op`**: install the 1Password app. In its settings, under Developer, enable "Integrate with 1Password CLI" so that `op` works. `fnox` reads the Bootstrap Secret through the 1Password provider.

## Networking and access

- **Tailscale** on the Mac: install the app and sign in to your tailnet. The Mac is the only device that connects to Sandboxes.
- **Rex** on the Mac: install the Rex app so that the `rex` command is on the Mac's `PATH`. Clients connect with `rex -S ssh://<user>@sandbox-<name>/run/rex/server.sock`. The socket path selects the system Rex server on the Sandbox; without it, Rex starts the login user's personal server instead.
- **SSH config**: each Sandbox writes its own file to `~/.ssh/config.d/virtual-sandbox-<sandbox>`. Create the directory and include it at the top of `~/.ssh/config`:

  ```sh
  mkdir -p ~/.ssh/config.d
  chmod 700 ~/.ssh
  ```

  ```
  Include config.d/*
  ```

- **Tailnet policy**: apply the rules in [tailnet-policy.md](tailnet-policy.md) and create the tagged Bootstrap Secret described there.
