# Mac setup

This guide sets up an Apple Silicon Mac to build and run Sandboxes as local microVMs. [docs/prerequisites.md](docs/prerequisites.md) lists what must be installed; this page gives the commands.

Replace the placeholders `<hostname>`, `<user>`, `<vault>`, `<item>` and `<path to this repository>` with your values. Run commands in the order given.

## 1. Overview

The setup installs, in this order:

- **Rosetta**: runs x86_64 binaries on the Mac.
- **Nix**: multi-user install with the daemon and flakes enabled.
- **nix-darwin**: manages the Mac configuration, including the Linux builder.
- **nix-rosetta-builder**: a Linux builder. It builds aarch64-linux natively, which Phase 1 needs. It builds x86_64-linux through Rosetta, which only the `azure` Target needs.
- **mise**: installs the tools this repository uses.
- **1Password app and `op`**: the vault that holds the Bootstrap Secret.
- **fnox**: reads the Bootstrap Secret from 1Password.
- **Tailscale**: the tailnet the Mac uses to reach a Sandbox.
- **Rex**: connects the Mac to Sandbox sessions.
- **SSH config include**: loads the per-Sandbox host entries.
- **Tailnet policy and Bootstrap Secret**: the access rules and the tagged key a Sandbox joins the tailnet with.

vfkit is not installed separately. It comes from nixpkgs through the Sandbox runner.

## 2. Rosetta

```sh
softwareupdate --install-rosetta --agree-to-license
```

## 3. Remove an old Nix install

Skip this section on a Mac without Nix. Check for an earlier install:

```sh
ls /nix                                  # "No such file or directory" when Nix is absent
dscl . -list /Users | grep -c _nixbld    # 0 when Nix is absent
ls /Library/LaunchDaemons | grep -i nix  # no output when Nix is absent
```

A leftover install makes the Nix installer stop with `build user _nixbld1 already exists, but with the UID ...`.

The commands below delete the Nix store volume at `/nix` and everything in it. Copy out anything you need from `/nix` first.

```bash
sudo launchctl bootout system/org.nixos.nix-daemon 2>/dev/null
sudo launchctl bootout system/org.nixos.darwin-store 2>/dev/null
sudo rm -f /Library/LaunchDaemons/org.nixos.nix-daemon.plist /Library/LaunchDaemons/org.nixos.darwin-store.plist
for u in $(dscl . -list /Users | grep '^_nixbld'); do sudo dscl . -delete /Users/$u; done
sudo dscl . -delete /Groups/nixbld
sudo sed -i '' '\|/nix apfs|d' /etc/fstab
sudo sed -i '' '/^nix$/d' /etc/synthetic.conf; [ -s /etc/synthetic.conf ] || sudo rm -f /etc/synthetic.conf
sudo rm -rf /etc/nix /var/root/.nix-profile /var/root/.nix-defexpr /var/root/.nix-channels ~/.nix-profile ~/.nix-defexpr ~/.nix-channels
sudo diskutil apfs deleteVolume /nix
```

If the Nix installer left backups, restore them to their original names:

```bash
for f in /etc/*.backup-before-nix; do [ -e "$f" ] && sudo mv "$f" "${f%.backup-before-nix}"; done
```

Reboot the Mac. macOS reads `/etc/synthetic.conf` only at boot.

## 4. Install Nix

Install Nix with the official multi-user installer:

```sh
curl -L https://nixos.org/nix/install | sh -s -- --daemon
```

Open a new terminal, then enable flakes:

```sh
echo 'experimental-features = nix-command flakes' | sudo tee -a /etc/nix/nix.conf
sudo launchctl kickstart -k system/org.nixos.nix-daemon
nix config show experimental-features   # must list flakes and nix-command
```

Record the build-user IDs. nix-darwin needs them:

```sh
dscl . -read /Users/_nixbld1 UniqueID        # prints e.g. UniqueID: 309
dscl . -read /Groups/nixbld PrimaryGroupID   # prints e.g. PrimaryGroupID: 30000
```

The values can differ from the nix-darwin defaults. Use them in the next section.

## 5. nix-darwin with nix-rosetta-builder

### 5.1 Create the configuration

Get the two values for the configuration:

```sh
scutil --get LocalHostName   # <hostname>
whoami                       # <user>
```

Create `~/.config/nix-darwin/flake.nix`. The directory can be anywhere; it is outside this repository.

```nix
{
  description = "nix-darwin configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-rosetta-builder = {
      url = "github:cpick/nix-rosetta-builder";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nix-darwin, nix-rosetta-builder, ... }:
    let
      # true: first switch, uses the stock nix.linux-builder.
      # false: second switch, nix-rosetta-builder replaces it.
      bootstrap = true;
    in
    {
      darwinConfigurations."<hostname>" = nix-darwin.lib.darwinSystem {
        modules = [
          {
            nixpkgs.hostPlatform = "aarch64-darwin";
            system.stateVersion = 6;
            system.primaryUser = "<user>";

            nix.settings = {
              experimental-features = [
                "nix-command"
                "flakes"
              ];
              trusted-users = [ "@admin" ];
            };

            security.pam.services.sudo_local.touchIdAuth = true;

            ids.uids.nixbld = 308;
            ids.gids.nixbld = 30000;
          }
        ]
        ++ (
          if bootstrap then
            [ { nix.linux-builder.enable = true; } ]
          else
            [
              nix-rosetta-builder.darwinModules.default
              { nix-rosetta-builder.onDemand = true; }
            ]
        );
      };
    };
}
```

Adjust the `ids` lines to your Mac:

- `ids.uids.nixbld` is the UID of `_nixbld1` minus 1. The example value `308` matches `_nixbld1` at UID 309.
- `ids.gids.nixbld` is the `PrimaryGroupID` of the `nixbld` group. The example value `30000` matches the group at GID 30000.
- If both values match the nix-darwin defaults (first UID 351, GID 350), delete both lines.

`security.pam.services.sudo_local.touchIdAuth = true` keeps Touch ID for `sudo`. Run `grep pam_tid /etc/pam.d/sudo_local` before the first switch. If it prints a line, keep the `touchIdAuth` line. If it prints nothing, delete the line.

### 5.1a Corporate TLS inspection (Zscaler)

Skip this section unless a proxy re-signs HTTPS traffic on this Mac. Check the certificate issuer for a public host:

```sh
curl -vI https://proxy.golang.org 2>&1 | grep issuer
```

If the issuer is your company's proxy, such as `Zscaler Intermediate Root CA`, Nix builds that download from the internet fail with `x509: certificate signed by unknown authority`. Nix's build environment doesn't read the macOS keychain, so it doesn't trust the proxy's root certificate. Give Nix a CA bundle that includes that root. Do not turn off certificate checks.

Export the root from the System keychain and combine it with the `cacert` bundle:

```sh
cd ~/.config/nix-darwin
security find-certificate -c "Zscaler Root CA" -p /Library/Keychains/System.keychain > zscaler-root.pem
cat "$(nix eval --raw nixpkgs#cacert.outPath)/etc/ssl/certs/ca-bundle.crt" zscaler-root.pem > ca-bundle.crt
```

Use the name from your keychain if it differs from `Zscaler Root CA`. Then add this line to `nix.settings` in `flake.nix`, with your user name:

```nix
ssl-cert-file = "/Users/<user>/.config/nix-darwin/ca-bundle.crt";
```

Rebuild `ca-bundle.crt` when the proxy's root changes or when the `cacert` package is updated.

### 5.2 First switch (builder bootstrap)

The first switch uses the stock `nix.linux-builder`. Keep `bootstrap = true;` in the file.

nix-darwin refuses to overwrite `/etc` files it does not manage. On a fresh install these are `/etc/nix/nix.conf` and, if present, `/etc/pam.d/sudo_local`. Check their content, then move them aside:

```sh
cat /etc/nix/nix.conf
sudo mv /etc/nix/nix.conf /etc/nix/nix.conf.before-nix-darwin
sudo mv /etc/pam.d/sudo_local /etc/pam.d/sudo_local.before-nix-darwin   # only if it exists
```

The first switch can also stop with `Unexpected files in /etc, aborting activation`, which names the files it won't overwrite. Common ones are `/etc/zshenv`, `/etc/zshrc` and `/etc/bashrc`. Homebrew's installer creates `/etc/zshenv`, which only sets the Homebrew PATH. If it's listed, check its content, then move it aside and copy its lines into `~/.zshenv`, so `op` and other Homebrew tools stay on PATH:

```sh
sudo mv /etc/zshenv /etc/zshenv.before-nix-darwin
cat >> ~/.zshenv <<'EOF'
# Homebrew environment
if [ -x /opt/homebrew/bin/brew ]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
fi
EOF
```

Then run the switch again. The installer's `/etc/zshrc` and `/etc/bashrc` backups are harmless and can stay.

Run the first switch:

```sh
cd ~/.config/nix-darwin
sudo -H nix --extra-experimental-features 'nix-command flakes' run nix-darwin/master#darwin-rebuild -- switch --flake .#<hostname>
```

The `--extra-experimental-features` flag is needed because moving `nix.conf` disables flakes until nix-darwin writes its own configuration. `-H` stops `sudo` from warning that `$HOME` is not owned by you.

Open a new terminal and verify:

```sh
command -v darwin-rebuild                     # /run/current-system/sw/bin/darwin-rebuild
sudo launchctl list | grep -i linux-builder   # shows org.nixos.linux-builder
nix config show experimental-features         # lists flakes and nix-command
```

### 5.3 Second switch (nix-rosetta-builder)

Set `bootstrap = false;` and switch again. This builds the builder VM image with the stock builder, which takes a while. Afterwards nix-rosetta-builder can rebuild itself.

```sh
cd ~/.config/nix-darwin
sed -i '' 's/bootstrap = true;/bootstrap = false;/' flake.nix
sudo -H /run/current-system/sw/bin/darwin-rebuild switch --flake .#<hostname>
```

Verify that a rosetta-builder launchd entry exists and the stock `linux-builder` entry is gone:

```sh
sudo launchctl list | grep -iE 'rosetta|linux-builder'
```

The output must show a rosetta-builder entry and must not show `org.nixos.linux-builder`.

### 5.4 Verify the builder

Build an aarch64-linux package. The output must be a `/nix/store/...-hello-*` path:

```sh
nix build --no-link --print-out-paths nixpkgs#legacyPackages.aarch64-linux.hello
```

Optional, needed only for the `azure` Target: the same build for x86_64-linux, which runs through Rosetta:

```sh
nix build --no-link --print-out-paths nixpkgs#legacyPackages.x86_64-linux.hello
```

### 5.5 Remove the builder

In `flake.nix`, replace the `{ nix-rosetta-builder.onDemand = true; }` line with:

```nix
{ nix-rosetta-builder.onDemand = true; nix-rosetta-builder.enable = false; }
```

Then run:

```sh
sudo -H /run/current-system/sw/bin/darwin-rebuild switch --flake .#<hostname>
```

## 6. mise

Install mise and activate it in your shell by following the [mise getting-started guide](https://mise.jdx.dev/getting-started.html).

In this repository, trust the configuration and install its tools. mise refuses to run an untrusted `mise.toml`.

```sh
cd <path to this repository>
mise trust
mise install
```

## 7. 1Password, op and fnox

1. Install the 1Password app and sign in.
2. Open 1Password → Settings → Developer and enable **Integrate with 1Password CLI**.
3. Check `op`:

   ```sh
   op whoami
   ```

4. Install fnox through mise:

   ```sh
   mise use -g fnox
   fnox --version
   ```

## 8. Tailscale

1. Install the Tailscale app and sign in to your tailnet.
2. Make sure the `tailscale` command is on `PATH`. If it is missing, enable the command-line tool in the Tailscale app's settings.
3. Check the connection:

   ```sh
   command -v tailscale
   tailscale status
   ```

   `tailscale status` lists this Mac.

## 9. Rex

1. Install the Rex app. It puts the `rex` command on `PATH`.
2. Check:

   ```sh
   rex version
   ```

## 10. SSH config include

Each Sandbox writes its own file to `~/.ssh/config.d/`. Create the directory and include it at the top of `~/.ssh/config`:

```sh
mkdir -p ~/.ssh/config.d && chmod 700 ~/.ssh
```

Add this line at the top of `~/.ssh/config`, above any `Host` block:

```
Include config.d/*
```

Check:

```sh
grep -n '^Include config.d/\*' ~/.ssh/config
```

## 11. Tailnet policy and Bootstrap Secret

Apply the rules in [docs/tailnet-policy.md](docs/tailnet-policy.md). That page also describes how to create the tagged, reusable, preauthorized, non-ephemeral Bootstrap Secret and store it in 1Password. This guide does not repeat its content.

Check that the Bootstrap Secret can be read:

```sh
op read 'op://<vault>/<item>/credential' >/dev/null && echo ok
```

## 12. Checklist

| Check | Command | Expected result |
| --- | --- | --- |
| Rosetta | `arch -x86_64 /usr/bin/true && echo ok` | `ok` |
| Nix flakes | `nix config show experimental-features` | lists `flakes` and `nix-command` |
| nix-darwin | `command -v darwin-rebuild` | `/run/current-system/sw/bin/darwin-rebuild` |
| Rosetta builder | `sudo launchctl list \| grep -iE 'rosetta\|linux-builder'` | a rosetta-builder entry, no `org.nixos.linux-builder` |
| aarch64-linux builds | `nix build --no-link --print-out-paths nixpkgs#legacyPackages.aarch64-linux.hello` | a `/nix/store/...-hello-*` path |
| mise tools | `cd <path to this repository> && mise ls` | `shellcheck` and `shfmt` installed |
| op | `op whoami` | your account details |
| fnox | `fnox --version` | a version number |
| Tailscale | `tailscale status` | this Mac is listed |
| Rex | `rex version` | a version number |
| SSH include | `grep -n '^Include config.d/\*' ~/.ssh/config` | the `Include` line with its line number |
| Bootstrap Secret | `op read 'op://<vault>/<item>/credential' >/dev/null && echo ok` | `ok` |

Running a Sandbox is covered by the Client template once it is available. See the Status section of [README.md](README.md).
