# How-to recipes

Recipes for common changes to a Sandbox. Each gives the goal, the file to edit and its marker, the code to add, how to apply it, and how to check it in the guest. Read [How it works](how-it-works.md) first for the layout.

## Two repositories

- **Framework repo**: this repository, `virtual-sandbox`. It holds Base (`modules/base/`), the Targets (`modules/targets/`), `lib.mkSandbox` and the Mac-side tasks in `tasks/`.
- **Client repo**: a private repository for one or more Clients, made from `templates/client/`. Its `sandboxes/<client>/` folders hold one file per Sandbox, and its `mise.toml` runs the framework's `up`, `down`, `destroy` and `status` tasks.

Commands that start with `mise run` run in the Client repo.

## Nix words used here

- **Module**: a file that sets values and imports other files, like an Ansible role or a Terraform module.
- **Option**: a typed setting with a default, like a Terraform variable.
- **`pkgs.<name>`**: a package from the nixpkgs catalog. Search for names at search.nixos.org/packages.
- **`environment.systemPackages`**: the packages that every shell in the guest can run, like `apt install`.
- **`systemd.services.<name>`**: a unit file that Nix writes for you.
- **`flake.lock`**: a lockfile, like `.terraform.lock.hcl`. `nix flake update` moves the pins, like `terraform init -upgrade`.

## Rules for every recipe

- A framework change reaches a Client's Sandboxes only after `nix flake update virtual-sandbox` in the Client repo. The Client pins the framework in its `flake.lock` until then. This includes the Mac-side tasks in `tasks/`.
- A change in the Client's own Sandbox file needs only `down` and `up`.
- Flakes see only files that git tracks. A new Sandbox file needs `git add` before `up`.
- The apply command is `mise run down <sandbox> microvm && mise run up <sandbox> microvm`, where `<sandbox>` is the Sandbox name, such as `example`.
- A Sandbox file can add a `modules` list. Its entries are modules whose settings apply to that Sandbox only. Recipes 1, 3, 4, 5 and 8 show it as the per-Sandbox alternative.

## 1. Add a binary to every Sandbox

**Goal:** a command on the PATH of every Sandbox.

**Edit:** framework repo, `modules/base/default.nix`, the list under `# HOW-TO: add a binary to the guest`. Find the package name at search.nixos.org/packages. It can differ from the command it installs.

```nix
  environment.systemPackages = with pkgs; [
    git
    gh
    azure-cli
    mise
    curl
    jq
    htop
  ];
```

**One Sandbox only:** in its Sandbox file in the Client repo:

```nix
  modules = [
    ({ pkgs, ... }: {
      environment.systemPackages = [ pkgs.htop ];
    })
  ];
```

**Apply:** for the framework edit, run `nix flake update virtual-sandbox` in the Client repo first. Then run the apply command.

**Verify:** `ssh sandbox-<sandbox>`, then `command -v htop`. It prints `/run/current-system/sw/bin/htop`.

## 2. Add an agent or CLI tool through mise

**Goal:** a tool that one Sandbox installs with mise, a version manager like asdf or nvm.

**Edit:** Client repo, `sandboxes/<client>/<sandbox>.nix`, the `agents` field. Its marker, `# HOW-TO: add an agent or CLI tool via mise`, is in the framework's `modules/base/mise.nix`.

```nix
  agents = {
    claude = "latest";
    node = "22";
  };
```

An entry named `claude` replaces the framework default `claude = "latest"`.

**Apply:** `down` and `up`. Nix writes `/etc/mise/config.toml` at build time.

**Where it is installed:** mise installs a tool the first time it is used, not at boot. Installs go to the Tool Cache, `/var/cache/sandbox-tools/mise/installs`. They survive `down` and `up`, and `destroy` removes them. The guest sets `MISE_YES=1`, so mise answers its prompts with yes and a first use does not wait for input.

**Verify:** in `ssh sandbox-<sandbox>`, run `cat /etc/mise/config.toml`, then `mise install`, which installs any listed tool still missing, then `ls /var/cache/sandbox-tools/mise/installs`.

## 3. Change the shell and environment variables

**Goal:** aliases, prompt settings and environment variables for the guest's shells and for Rex panes.

**Shell:** framework repo, `modules/base/mise.nix`, marker `# HOW-TO: change the interactive shell`. Keep the `mise activate` line already in `programs.bash.interactiveShellInit`. Add these options next to it:

```nix
  programs.bash.shellAliases = {
    ll = "ls -la";
  };
  programs.bash.promptInit = ''
    PS1="[example] $PS1"
  '';
```

**Environment variables:** two places, chosen by who reads the variable.

- `environment.variables` in the framework's `modules/base/mise.nix` applies to user sessions, such as an SSH login. systemd services do not get it.
- `services.rex.environment` in the framework's `modules/base/rex.nix`, marker `# HOW-TO: give Rex panes an environment variable`, applies to the Rex server and the panes it starts. Login shells do not get it.

Add a line to the `environment` block in `modules/base/rex.nix`:

```nix
      MY_VAR = "value";
```

**One Sandbox only:** in its Sandbox file, `modules = [ { environment.variables.MY_VAR = "value"; services.rex.environment.MY_VAR = "value"; } ];`, written over several lines.

**Apply:** for the framework edit, update the framework in the Client repo first. Then run the apply command.

**Verify:** in `ssh sandbox-<sandbox>`, run `echo $MY_VAR`. For a Rex pane, connect with `rex -S ssh://<user>@sandbox-<sandbox>/run/rex/server.sock`, where `<user>` is the Sandbox user (`sandbox` by default), and run `echo $MY_VAR` in a pane.

## 4. Add a systemd service or timer

**Goal:** a job that the guest runs on a schedule, or a service it keeps running.

**Edit:** framework repo, `modules/base/default.nix`, marker `# HOW-TO: add a systemd unit or timer`. For one Sandbox, put the same blocks in its `modules` list, with `{ pkgs, ... }:` in front.

```nix
  systemd.services.my-job = {
    description = "My job";
    environment.MY_VAR = "value";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.coreutils}/bin/date";
    };
  };

  systemd.timers.my-job = {
    wantedBy = [ "timers.target" ];
    timerConfig.OnCalendar = "daily";
  };
```

The timer starts the service of the same name. The `environment` attribute sets variables for this unit only.

**Apply:** for the framework edit, update the framework in the Client repo first. Then run the apply command. Nix writes the units at build time, so they exist again after every boot.

**Verify:** in `ssh sandbox-<sandbox>`, run `systemctl list-timers my-job.timer`, then `sudo systemctl start my-job.service`, then `systemctl status my-job.service`. The last lines show the run.

## 5. Open a firewall port or trust an interface

**Goal:** let traffic reach a port in the guest, or accept all traffic on an interface.

**Edit:** framework repo, `modules/base/default.nix`, marker `# HOW-TO: open a port or trust an interface`. Add the port and the interface in the block under that marker:

```nix
  networking.firewall.allowedTCPPorts = [ 8080 ];
  networking.firewall.trustedInterfaces = [ "eth1" ];
```

For one Sandbox, put the same two settings in its `modules` list.

Port 22 for local SSH is opened by `ssh.nix` when `access.ssh` is on. With `access.tailscale` on, `tailscale.nix` already trusts `tailscale0`, so traffic from the tailnet is accepted on every port. Which tailnet peers can connect is still decided by [tailnet-policy.md](tailnet-policy.md). `allowedTCPPorts` opens a port on every interface, and trusting an interface accepts all of its traffic. Find interface names with `ip -br link` in the guest.

**Apply:** for the framework edit, update the framework in the Client repo first. Then run the apply command.

**Verify:** in `ssh sandbox-<sandbox>`, run `sudo iptables -S nixos-fw | grep 8080`.

## 6. Change CPU, memory or the Tool Cache size

**Goal:** more or fewer vCPUs, more or less memory, or a different Tool Cache size.

**Edit:** Client repo, `sandboxes/<client>/<sandbox>.nix`, the `resources` field. Markers: `# HOW-TO: change CPU, memory or disk` in the framework's `modules/targets/microvm/default.nix`, and `# HOW-TO: change how resources map to VM settings` in `lib/sizing.nix`.

```nix
  resources = {
    vcpu = 4;
    memoryGiB = 8;
    diskGiB = 40;
  };
```

**Apply:** for `vcpu` and `memoryGiB`, run `down` and `up`. `up` creates the Tool Cache image only when it is missing, so a new `diskGiB` needs a reset: `mise run destroy <sandbox> microvm`, then `mise run up <sandbox> microvm`. `destroy` deletes the mise installs and the Tailscale state, so follow recipe 11 for the tailnet machine.

**Verify:** in `ssh sandbox-<sandbox>`, run `nproc` for the vCPU count, `grep MemTotal /proc/meminfo` for the memory, which is a little under the new size, and `df -h /var/cache/sandbox-tools` for the Tool Cache.

## 7. Add a second Sandbox, or run two at once

**Goal:** a second Sandbox, with its own name, VM and Tool Cache.

**Edit:** Client repo.

1. Copy `sandboxes/example-corp/example.nix` to `sandboxes/<client>/<name>.nix`, where `<client>` is the Client's folder, and set `name` (letters, digits, `_` or `-`), `resources`, `workspace.localPath` and `agents`.
2. Run `git add sandboxes/<client>/<name>.nix`. Every `.nix` file in a Client folder is read, so `sandboxes/default.nix` needs no change.

**Apply:** run `mise run up <name> microvm`. Run `up` once for each Sandbox that should run. `up` checks only the other targets of the same Sandbox. Each Sandbox has its own hostname `sandbox-<name>`, its own state folder under `~/.local/state/virtual-sandbox/<name>/`, its own Tool Cache image, and a MAC address derived from its name.

The tasks do not check that two Sandboxes use the same `workspace.localPath`. Give each its own folder unless sharing is intended.

**Verify:** `mise run status example microvm` and `mise run status second microvm` both print `running`. Then `ssh sandbox-second` and `hostname` print `sandbox-second`.

## 8. Share another folder from the Mac

**Goal:** a Mac folder that the guest sees at a path of your choice. The Workspace is the one share every Sandbox already has.

**Edit, guest side:** a `fileSystems` entry. Its marker, `# HOW-TO: add a host folder share`, is in the framework's `modules/targets/microvm/default.nix`. For one Sandbox, put it in the `modules` list of its file:

```nix
  modules = [
    {
      fileSystems."/mnt/data" = {
        device = "data";
        fsType = "virtiofs";
      };
    }
  ];
```

`device` is the share's tag, and the same tag must appear in the `up` task. `/mnt/data` is the path in the guest.

**Edit, Mac side:** framework repo, `tasks/up`. Add a `--device` line with the same tag, next to the existing `--device` lines in the `nohup script` command. The Mac folder must exist before `up` runs:

```bash
		--device "virtio-fs,sharedDir=/Users/you/Data,mountTag=data" \
```

**Apply:** the `tasks/up` edit is a framework change, so update the framework in the Client repo first. Then run `down` and `up`.

**Verify:** in `ssh sandbox-<sandbox>`, run `findmnt /mnt/data`, which shows a `virtiofs` mount. A file written under `/mnt/data` appears in the Mac folder. The default Sandbox uid matches the first macOS user, so the files keep their owner.

## 9. Update nixpkgs, microvm or rex

**Goal:** newer versions of the framework's inputs. nixpkgs is the package catalog and the NixOS modules. microvm builds the VM runner. rex is the Rex server and client.

**Framework repo:** the inputs are pinned in the framework's own `flake.lock`.

```sh
nix flake update
nix flake check
```

`nix flake update` moves every input to its newest revision. `nix flake update nixpkgs` moves only the named one. If the check passes, commit the new `flake.lock`. To return to the pinned revisions, run `git checkout flake.lock` before committing.

**Client repo:** a Client gets the update only after it moves its own pin:

```sh
nix flake update virtual-sandbox
git diff flake.lock
```

Then run `down` and `up`.

**Verify:** in `ssh sandbox-<sandbox>`, run `nixos-version`. The version string changes when nixpkgs moves.

## 10. Debug a Sandbox that does not start or misbehaves

No marker applies to this recipe.

**Check the state:** `mise run status <sandbox> microvm` prints `running` or `stopped`.

**Read the boot log:** `~/.local/state/virtual-sandbox/<sandbox>/console.log` holds the output of vfkit and the guest. When `up` fails during boot, it names this file. `tail -n 100` shows the end of it.

**Read the guest's units:** in `ssh sandbox-<sandbox>`, run `systemctl status tailscaled-autoconnect`, then `sudo journalctl -b -u tailscaled-autoconnect`. This applies with `access.tailscale` on. `-b` limits the output to the current boot. `sudo` needs no password for the Sandbox user, because Base sets `security.sudo.wheelNeedsPassword = false`. Other units from Base are `rex`, the Rex server, always; `tailscaled` and `tailscaled-first-login-restart` with `access.tailscale`; and `sshd` and `sandbox-ssh-key` with `access.ssh`. `sandbox-ssh-key` copies the public key from the Bootstrap share to `/run/sandbox-ssh` before `sshd` starts. If the key is missing there, the unit did not run, so check `systemctl status sandbox-ssh-key` and `cat /run/sandbox-ssh/authorized_keys.d/<user>`.

**Check the address:** with `access.ssh` on, the guest's address comes from the Mac's DHCP lease file. On the Mac, run `grep -A4 'name=sandbox-<sandbox>' /var/db/dhcpd_leases`. The `ip_address` line is the address `up` writes into the SSH entry, and `ssh sandbox-<sandbox>` connects to it.

The lease file can hold several records for `name=sandbox-<sandbox>`. Older ones have a `hw_address` or `identifier` that starts with `ff,`. They come from boots before the guest sent its MAC address. The record `up` uses has `hw_address=1,<mac without leading zeros>`, for example `1,2:50:d8:58:e0:98`.

**`Permission denied (publickey)`:** check that `cat ~/.local/state/virtual-sandbox/<sandbox>/ssh/key.pub` matches the item in 1Password, and that `SSH_AUTH_SOCK="$HOME/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock" ssh-add -L` lists it. If the item is not listed, see `agent.toml` in recipe 13.

**Check Rex:** `rex -S ssh://<user>@sandbox-<sandbox>/run/rex/server.sock`. `up` prints this address when it finishes, as `Connect (ssh)`.

**Rebuild after a bad change:** `up` runs `nix build` before it starts the VM, so a broken Nix file fails there, and the error names the file and the line. To check a change without starting the VM, run `nix build --no-link --show-trace .#<sandbox>-microvm` in the Client repo. Fix the file, then run `down` and `up`. To undo a change, revert the file in git, then run `down` and `up`.

Edits made in the guest, such as a file in `/etc`, are lost on the next boot. Make the change in Nix and apply it.

## 11. Reset a Sandbox

**Goal:** a Sandbox that starts from an empty Tool Cache, with a new tailnet node.

**Run:** `mise run destroy <sandbox> microvm`, then `mise run up <sandbox> microvm`.

**What it deletes:** the folder `~/.local/state/virtual-sandbox/<sandbox>/`. It holds the Tool Cache image, which contains the mise installs and the Tailscale state. It also holds the VM runner, `console.log` and the control socket. If the guest is running, `destroy` logs it out of the tailnet first (with `access.tailscale` on), then stops it.

**What it keeps:** the Workspace folder on the Mac, the file `~/.ssh/config.d/virtual-sandbox-<sandbox>`, and the Sandbox file in the Client repo.

**Tailnet machine:** With `access.tailscale` on (the default), if the old machine is still listed, `destroy` prints a line that says to remove `sandbox-<sandbox>` in the Tailscale admin console. Remove it under Machines. The next `up` registers a new node.

If a Sandbox ran with `access.tailscale` on and is destroyed with it off, `destroy` does not touch the tailnet, so it prints no hint. Remove the old `sandbox-<sandbox>` machine in the admin console before the next tailnet boot. Otherwise the new node is named `sandbox-<sandbox>-1`.

**Verify:** `mise run status <sandbox> microvm` prints `running`, and the Tailscale admin console lists one machine for the Sandbox.

## 12. Connect from an iPad (Rex for iOS)

**Goal:** open a Sandbox's Rex server from Rex for iOS on the iPad, over the tailnet, without the SSH hop.

**Prerequisites:**

- The iPad is on the tailnet as the user's own device: the Tailscale app is installed, signed in to the user's account, and connected. Rex for iOS reaches the Sandbox through it; when the Tailscale app is switched off, the connection drops. Rex for iOS also has its own Tailscale setting (Settings > Tailscale); that path has not been verified here.
- In the Tailscale admin console, MagicDNS and HTTPS certificates are on (DNS page).
- `access.tailscale` is on for the Sandbox (the default). With it off, the Sandbox has no tailnet node and no HTTPS address.
- The tailnet policy allows the user to reach `tag:sandbox:443`. See [Tailnet policy](tailnet-policy.md).

**Edit:** none. The Sandbox publishes Rex on port 443 of its tailnet node with Tailscale Serve. Its marker, `# HOW-TO: change how Rex is reached over the tailnet`, is in the framework's `modules/base/rex.nix`.

**Apply:** on the Mac, run `mise run up <sandbox> microvm`. Its `Connect (tailnet)` line prints the address, `https://sandbox-<sandbox>.<tailnet>.ts.net`. In Rex for iOS, add a host with that address.

In Rex for iOS, add a new remote host by hand and enter the full address, `https://sandbox-<sandbox>.<tailnet>.ts.net`. Hosts added on the Mac with `rex hosts add` did not appear on the iPad, so add it on each device. Then open the host.

The first connection may take about 10 seconds while the certificate for the name is issued. Later connections are immediate.

**Verify:** in Rex for iOS, the host lists the Sandbox's sessions. A new session opens a shell as the Sandbox user, and `id -un` prints `sandbox`.

**Troubleshooting:** if the host does not connect, check the Serve unit in the guest. In `ssh sandbox-<sandbox>`, or from the Mac as one command:

```sh
ssh sandbox-<sandbox> 'systemctl status rex-tailscale-serve; journalctl -u rex-tailscale-serve -b'
```

`-b` limits the log to the current boot. The unit is `active` when Serve maps `https://sandbox-<sandbox>.<tailnet>.ts.net` to Rex's socket.

## 13. Choose how a Sandbox is reached (local SSH, tailnet, or both)

**Goal:** choose which ways the Mac reaches a Sandbox: over local SSH on the VM network, over the tailnet, or over both. Both are on by default.

**Edit:** Client repo, `sandboxes/<client>/<sandbox>.nix`, the `access` field. Its marker, `# HOW-TO: choose how a Sandbox is reached`, is in the framework's `modules/base/options.nix`, above the option.

```nix
  access = {
    tailscale.enable = true;
    ssh.enable = true;
    ssh.key = "op://<vault>/<item>";
  };
```

The three combinations:

- **Both** (the default): `tailscale.enable` and `ssh.enable` are on. The Sandbox needs `access.ssh.key` and the `TAILSCALE_AUTH_KEY` reference in `fnox.toml`. Reached by `ssh sandbox-<sandbox>`, by `rex -S ssh://…`, and by the HTTPS address and Tailscale SSH.
- **Local only**: `tailscale.enable = false`. The Sandbox needs no auth key and no fnox entry, and `up` never reads fnox. Reached by `ssh sandbox-<sandbox>` and `rex -S ssh://…` only. The HTTPS address and the iPad path do not exist.
- **Tailnet only**: `ssh.enable = false`. The key is not read, so `ssh.key` can be removed. Reached over the tailnet only, by Tailscale SSH and the HTTPS address.

With both switches on, `sandbox-<sandbox>` goes to the VM network address. The tailnet path is `ssh sandbox@sandbox-<sandbox>.<tailnet>.ts.net`, which uses Tailscale SSH and no 1Password key. `up` writes no SSH entry for that full name. The first connection asks you to accept the host key. Until it is accepted, `ssh -o BatchMode=yes` fails with `Host key verification failed`.

Setting both switches to `false` fails the build with an assertion.

**The SSH key:** the Sandbox's key is an SSH Key item in 1Password.

1. Create an SSH Key item in 1Password for the Sandbox. Its public key is in the `public key` field, which `up` reads.
2. Turn on 1Password → Settings → Developer → **Use the SSH agent**.
3. If the item is not in the Personal or Private vault, list it in `~/.config/1Password/ssh/agent.toml`. The agent serves keys from the Personal or Private vault only, unless that file lists others. Once the file exists, the agent serves only the entries it lists, so add the Personal or Private vault as its own entry too if its keys are still needed:

   ```toml
   [[ssh-keys]]
   vault = "Private"
   ```

   Use the vault's name as 1Password shows it, `Personal` or `Private`.

4. Set `access.ssh.key = "op://<vault>/<item>"` in the Sandbox file.

`up` needs 1Password unlocked whenever `access.ssh` is on, even with `access.tailscale` off.

**Apply:** `down` and `up`, as in the apply command in the rules above. `up` reads the public key and passes it to the guest at boot, so a fresh boot brings it back.

**Verify:** `ssh sandbox-<sandbox> hostname` prints `sandbox-<sandbox>` with no password prompt. With `access.ssh` on, `mise run status <sandbox> microvm` prints `running (<ip>)`, and `up` prints `ssh sandbox-<sandbox>   # <ip> on the VM network`, for example `ssh sandbox-<sandbox>   # 192.168.64.5 on the VM network`. The `rex -S ssh://…` form uses the same `sandbox-<sandbox>` entry. With `access.tailscale` off, `up` asks 1Password once, for `op`, and reads no fnox entry.
