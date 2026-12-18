# Client repository

Sandbox definitions for one Client, built on the virtual-sandbox framework.

## Setup

1. Create a private repository for the Client and copy this template into it:

   ```sh
   nix flake init -t github:OWNER/virtual-sandbox#client
   git init && git add -A
   ```

   Flakes read only tracked files, so `git add -A` must run before any `nix` command.

2. Replace `OWNER` in `flake.nix` with the GitHub owner of the framework repository.

3. Set `workspace.localPath` in `sandboxes/example.nix` to the Client code on this Mac. To add a Sandbox, copy that file, change `name` and `workspace.localPath`, and list it in `sandboxes/default.nix`.

4. Set the 1Password reference for `TAILSCALE_AUTH_KEY` in `fnox.toml`. The framework's `SETUP.md` (section 7) describes the 1Password item.

5. Install the tools and trust this repository's `mise.toml`:

   ```sh
   mise trust && mise install
   ```

## Run a Sandbox

```sh
mise run up example microvm
rex -S ssh://sandbox@sandbox-example/run/rex/server.sock
```

The `/run/rex/server.sock` path selects the system Rex server on the Sandbox; without it, Rex starts the login user's personal server instead. To save the address, add it once and then connect by host name:

```sh
rex hosts add sandbox-example ssh://sandbox@sandbox-example/run/rex/server.sock
rex -S sandbox-example
```

The `up`, `down`, `destroy` and `status` tasks live in `.mise/tasks/`.
