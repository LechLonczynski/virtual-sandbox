# Client repository

Sandbox definitions for one Client, built on the virtual-sandbox framework.

## Setup

1. Create a private repository for the Client and copy this template into it:

   ```sh
   nix flake init -t github:LechLonczynski/virtual-sandbox#client
   git init && git add -A
   ```

   Flakes read only tracked files, so `git add -A` must run before any `nix` command.

2. Set `workspace.localPath` in `sandboxes/example-corp/example.nix` to the Client code on this Mac. To add a Sandbox, copy that file to `sandboxes/<client>/<name>.nix`, change `name` and `workspace.localPath`, and `git add` it. Every `.nix` file in a Client folder is read automatically.

3. Set the 1Password reference for `TAILSCALE_AUTH_KEY` in `fnox.toml`. The framework's `SETUP.md` (section 7) describes the 1Password item.

4. Install the tools and trust this repository's `mise.toml`:

   ```sh
   mise trust && mise install
   ```

## Run a Sandbox

```sh
mise run up example microvm
rex -S https://sandbox-example.<tailnet>.ts.net
```

The HTTPS address is the Sandbox's Rex server on its tailnet node. Use it from the Mac and from Rex for iOS on the iPad. `up` prints it as `Connect (tailnet)`, with `<tailnet>` filled in from your tailnet. Replace `<tailnet>` in the commands below with that suffix.

The SSH form reaches the same server over SSH. The `/run/rex/server.sock` path selects the system Rex server on the Sandbox; without it, Rex starts the login user's personal server instead:

```sh
rex -S ssh://sandbox@sandbox-example/run/rex/server.sock
```

To save an address, add it once and then connect by host name:

```sh
rex hosts add sandbox-example https://sandbox-example.<tailnet>.ts.net
rex -S sandbox-example
```

The `up`, `down`, `destroy` and `status` tasks are Nix apps of the framework, defined in `mise.toml`. They move with the framework version pinned in `flake.lock`: run `nix flake update virtual-sandbox` to take a newer one.
