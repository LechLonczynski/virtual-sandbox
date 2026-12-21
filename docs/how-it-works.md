# How it works

This guide is for a reader who knows Linux and infrastructure as code (Terraform, Ansible) but does not know Nix. Read section 1 first. Section 2 follows a change from the Client's Sandbox file down to the running guest. Section 3 shows what happens at boot and what survives a restart.

The domain terms (Client, Sandbox, Base, Target, Workspace, Tool Cache, Bootstrap Secret) are defined in [GLOSSARY.md](../GLOSSARY.md).

## 1. Nix in IaC terms

Nix reads a set of files and computes the full configuration of a machine. It then builds that configuration into read-only artifacts. The table maps each Nix word to something you already know.

| Nix | Closest IaC or Linux idea | Where it appears here |
|---|---|---|
| Module | An Ansible role or a Terraform module: a file that sets values and imports other files | `modules/base/default.nix`, `modules/targets/microvm/default.nix` |
| Option | A Terraform variable with a type and a default | `virtualSandbox.resources.memoryGiB`, declared in `modules/base/options.nix` |
| `config` | The merged plan: every module applied together | `nixosConfigurations.<name>-microvm.config` |
| `pkgs.<name>` | A package from the nixpkgs catalog, searchable at search.nixos.org | `pkgs.git` in `modules/base/default.nix` |
| `environment.systemPackages` | `apt install` for every shell in the guest | `modules/base/default.nix` |
| `systemd.services.<name>` | A unit file, written by Nix | `systemd.services.tailscaled-autoconnect` in `modules/base/tailscale.nix` |
| Flake inputs | The providers and modules that a root module uses | `nixpkgs`, `microvm` and `rex` in `flake.nix` |
| Flake outputs | What the flake offers to other flakes | `lib.mkSandbox`, `nixosModules.base`, `checks` in `flake.nix` |
| `flake.lock` | A lockfile, like `.terraform.lock.hcl` | `flake.lock` |
| `nix flake update` | `terraform init -upgrade` | Moves every input to a newer revision |
| `nix flake check` | `terraform validate` plus tests | Builds the outputs in `checks/` |
| Derivation | A build recipe: its inputs and the commands that produce an output | Each runner and guest is one |
| Store path | An immutable artifact named by a hash of its inputs. Same inputs give the same path | `/nix/store/<hash>-<name>` |
| `nix build` | Build the artifact. Nothing is applied to a running machine | `up` runs `nix build` for `<name>-microvm` |

Three consequences follow from the table:

- The guest's `/nix/store` is a read-only disk. Its root filesystem is a tmpfs, which is emptied on every boot.
- There is no `apply` inside the guest. No `nixos-rebuild` runs there, and a file changed on the guest is lost on the next boot. The Workspace and the Tool Cache are the only exceptions.
- Changes go through the Mac. `up` runs `nix build` every time, so a changed Sandbox file or Base module reaches the guest on the next `down` and `up`.

## 2. Repo walkthrough

The order below is the order a change flows: Client Sandbox file, then `mkSandbox`, then Base, then the Target, then the runner, then the `up` task, then vfkit, then the guest. Paths are relative to the framework repo. The `templates/client/` files are the starter files for a Client repo.

### Client Sandbox files: `templates/client/sandboxes/`

`templates/client/sandboxes/default.nix` reads the Sandboxes of a Client repo. It takes every `.nix` file in each Client folder, `sandboxes/<client>/<name>.nix`, so nothing is listed by hand. A private Client repo can hold several Clients, one folder each. Symlinks are skipped on purpose. Its marker is `# HOW-TO: add a Sandbox`. `templates/client/sandboxes/example-corp/example.nix` is the example Sandbox for Example Corp, with its `name`, `resources`, `workspace.localPath`, `agents` and `access`. Its fields are the arguments of `mkSandbox`. These are plain values, so a Client edits them and nothing else.

### The Client flake: `templates/client/flake.nix`

This is the flake of the Client repo. Its `virtual-sandbox` input points at the framework repo. It stops evaluation when two Sandboxes share a name. It calls `lib.mkSandbox` once for each Sandbox and merges the results into one set of outputs. It also re-exports the framework's `apps`, so `nix run .#up` works in the Client repo. The input already points at `github:LechLonczynski/virtual-sandbox`, so nothing in the file needs editing.

### `mkSandbox`: `lib/default.nix`

This function runs once for each Sandbox. It takes `name`, `resources`, `workspace` and the optional `agents`, `access`, `user` and `modules`. It returns these outputs for the Sandbox:

- `nixosConfigurations.<name>-microvm`: the guest system.
- `packages.aarch64-darwin.<name>-microvm`: the VM runner.
- `sandboxes.<name>`: plain data, such as the hostname and the Workspace path, that the mise tasks read with `nix eval`.
- `checks.aarch64-darwin.<name>-microvm` and `checks.aarch64-darwin.<name>-sandbox`: the runner, and the Sandbox data as a JSON file. `nix flake check` in a Client repo runs both for every Sandbox.

The guest is built from Base, then the Target module, then the `virtualSandbox.*` values of the Sandbox, then any extra modules from the Sandbox file. Evaluation fails when `workspace.localPath` is missing. The markers are `# HOW-TO: add a Sandbox` and `# HOW-TO: add a Target`.

### Resource mapping: `lib/sizing.nix`

This file turns the abstract `resources` (vCPUs, GiB of memory, GiB of disk) into the values the microvm Target needs: `vcpu`, `mem` in MiB, and `toolCacheSizeGiB`. Its marker is `# HOW-TO: change how resources map to VM settings`.

### Base: `modules/base/`

Base is the configuration that every Sandbox gets, whatever its Target.

- `modules/base/options.nix` declares the `virtualSandbox.*` options: `name`, `user.name`, `user.uid`, `resources.*`, `agents`, `access.tailscale.enable`, `access.ssh.enable`, `access.ssh.key`, `workspace.mountPoint`, `toolCache.mountPoint`, `bootstrap.unit` and `tailscale.stateDir`. A Sandbox sets most of them. The Target sets `bootstrap.unit` and `tailscale.stateDir`. Its marker is `# HOW-TO: choose how a Sandbox is reached`.
- `modules/base/default.nix` sets the guest user, the packages, the network, the firewall, the mount-point folders and the hostname `sandbox-<name>`. Its markers are `# HOW-TO: change the guest user`, `# HOW-TO: add a binary to the guest`, `# HOW-TO: change networking`, `# HOW-TO: open a port or trust an interface` and `# HOW-TO: add a systemd unit or timer`.
- `modules/base/mise.nix` writes each entry of `agents` into `/etc/mise/config.toml`. mise installs the tool the first time it runs, into the Tool Cache. It also sets the interactive shell. Its markers are `# HOW-TO: add an agent or CLI tool via mise` and `# HOW-TO: change the interactive shell`.
- `modules/base/ssh.nix` runs OpenSSH on the VM network when `access.ssh.enable` is on. Logins are by public key only, and root login is off. The `sandbox-ssh-key` unit installs the public key from the Bootstrap share before sshd starts.
- `modules/base/tailscale.nix` joins the tailnet with the Bootstrap Secret when `access.tailscale.enable` is on. Tailscale SSH serves port 22 on the tailnet address.
- `modules/base/rex.nix` runs the Rex server as a system unit under the Sandbox user, on the socket `/run/rex/server.sock`. It also replaces the `rex` command with a wrapper that points at that socket. Its marker is `# HOW-TO: give Rex panes an environment variable`.

### The microvm Target: `modules/targets/microvm/default.nix`

The Target runs the guest as a VM under vfkit. It sets the hardware from `lib/sizing.nix`, gives the guest one NAT network interface, and declares three mounts:

- the Workspace, a virtiofs share with the tag `workspace`, mounted at `/workspace`;
- the Bootstrap Secret, a virtiofs share with the tag `bootstrap`, mounted read-only at `/run/bootstrap`;
- the Tool Cache, a second virtual disk at `/dev/vdb`, formatted as ext4 on first use, mounted at `/var/cache/sandbox-tools`.

It also points Base at the mount unit `run-bootstrap.mount` and at a `tailscale` folder on the Tool Cache. Its markers are `# HOW-TO: change CPU, memory or disk` and `# HOW-TO: add a host folder share`.

### The runner: `packages.aarch64-darwin.<name>-microvm`

microvm.nix builds the runner from the Target module. It is a directory that holds `bin/microvm-run`, the script that starts vfkit with the VM settings. The `up` task builds it with `nix build` and links it at `runner` in the Sandbox state folder (section 4).

### The `up` task: `tasks/up`

`mise run up <sandbox> microvm` starts the VM on the Mac. `mise run` runs `nix run .#up` in the Client repo. That starts the copy of `up` that Nix built into the store from `tasks/`, at the framework revision pinned in the Client's `flake.lock`. The task reads the Sandbox data with `nix eval`, reads the SSH public key from 1Password when `access.ssh` is on, writes the Bootstrap folder, builds the runner, starts vfkit and waits for SSH on each path that is on. Section 3 gives the order of steps.

### vfkit

vfkit is the Mac process that runs the VM on Apple's Virtualization framework. `up` starts the runner, and so vfkit, under `script(1)`, which gives vfkit the terminal that its console needs. The `--restful-uri` option exposes its REST API on `control.sock`. The tasks `status` and `down` use that API.

### Other framework files

- `flake.nix` declares the inputs, the outputs and the formatter. Its marker is `# HOW-TO: update inputs`. It also exports the task package as the apps `up`, `down`, `destroy` and `status`.
- `tasks/default.nix` builds the four tasks and `_lib.sh` into one package, `client-tasks`, and puts jq on the PATH of each task.
- `checks/base.nix` builds Base as a NixOS system for each Linux architecture, with a tmpfs root.
- `checks/microvm.nix` builds the example runner and evaluates the example guest.

Both check files run in `nix flake check`.

### The other tasks: `down`, `destroy`, `status`, `_lib.sh`

`down` stops the VM through `control.sock`, and kills vfkit if the VM does not answer. `destroy` logs a running guest out of the tailnet, runs `down` and then deletes the state folder. `status` prints `running` or `stopped` for each target. `_lib.sh` holds the shared helpers. These files sit in `tasks/`.

### Mac-side files: `templates/client/fnox.toml` and `templates/client/mise.toml`

`fnox.toml` defines `TAILSCALE_AUTH_KEY`, which 1Password supplies. `up` reads it with `fnox get`, only with `access.tailscale` on. `mise.toml` installs fnox and holds four thin tasks, one for each task in `tasks/`. Each one runs the matching flake app with `nix run`. The tasks get jq from their package, so the Mac installs no jq for them.

## 3. Boot and data flow

The steps run in this order. Mac steps are marked MAC and guest steps GUEST.

```
MAC   mise run up <name> microvm
  1.  with access.ssh: op item get ... -> state/ssh/key.pub
                       copied to state/bootstrap/ssh-authorized-keys
  2.  with access.tailscale: fnox get TAILSCALE_AUTH_KEY -> state/bootstrap/tailscale-authkey
  3.  create state/tool-cache.img once, sized from diskGiB
  4.  nix build -> state/runner
  5.  start vfkit under script(1), with
        virtio-fs  workspace  <- the Workspace folder on the Mac
        virtio-fs  bootstrap  <- state/bootstrap
        virtio-blk            <- state/tool-cache.img
        REST API on state/control.sock

GUEST sandbox-<name>
  6.  boot from the read-only store disk; the root is a tmpfs
  7.  mount /workspace, /run/bootstrap (read-only) and /var/cache/sandbox-tools
  8.  with access.tailscale: tailscaled-autoconnect runs once /run/bootstrap is mounted
        first boot: logs in with the key; tailscaled-first-login-restart
                    then restarts tailscaled once
        later boots: the node is already logged in, so no login is sent
  9.  with access.ssh: sandbox-ssh-key copies the key to /run/sandbox-ssh,
        then sshd starts
  10. the Rex server starts as a system unit
        with access.tailscale: rex-tailscale-serve publishes Rex on the node (443)

MAC   up keeps waiting
  11. with access.ssh: the guest's address from /var/db/dhcpd_leases, by its MAC,
        then nc -z <ip> 22, every 2 s, for up to 5 min
  12. with access.tailscale: nc -z sandbox-<name> 22, every 2 s, for up to 5 min
  13. remove state/bootstrap (the Bootstrap folder)
  14. write ~/.ssh/config.d/virtual-sandbox-<name>
        with access.ssh: HostName <ip>, IdentityAgent (the 1Password agent),
        IdentityFile state/ssh/key.pub
```

`up` deletes the Bootstrap folder only after the guest answers on each path that is on. If `up` fails or is stopped, its exit trap and `down` delete the folder too.

### What persists and what is wiped

| Kept across `down` and `up` | Wiped on every boot |
|---|---|
| The Workspace folder on the Mac. The tasks never delete it | Everything else on the guest root, including the home directory, `/run` and the login sessions |
| The Tool Cache image: mise installs in `/var/cache/sandbox-tools/mise`, mise caches in `/var/cache/sandbox-tools/cache`, and tailscaled state in `/var/cache/sandbox-tools/tailscale` | |

The tailscaled state is the node's identity on the tailnet, so it is kept with the Tool Cache. `destroy` deletes the Tool Cache image, and so this state. Then the tailnet machine must be removed by hand in the Tailscale admin console.

## 4. Where things live on the Mac

Each Sandbox has a state folder, `~/.local/state/virtual-sandbox/<sandbox>/`. If `XDG_STATE_HOME` is set, the folder is under that path instead.

| Path in the state folder | What it is |
|---|---|
| `runner/` | The VM runner, linked by `nix build` |
| `tool-cache.img` | The Tool Cache disk. It is a sparse file, created once |
| `console.log` | Console output of vfkit and the guest. Read it when `up` fails |
| `control.sock` | The vfkit REST API. `status` and `down` use it |
| `vfkit.pid` | The process id of the VM process |
| `ssh/key.pub` | The SSH public key that `up` read from 1Password, with `access.ssh`. The SSH entry's `IdentityFile` points at it |
| `bootstrap/` | The Bootstrap folder: `tailscale-authkey` (the Bootstrap Secret, with `access.tailscale`) and `ssh-authorized-keys` (with `access.ssh`). It exists only while `up` runs |

The SSH entry is `~/.ssh/config.d/virtual-sandbox-<sandbox>`. It defines the host `sandbox-<name>`, the guest user and the host-key settings. With `access.ssh`, it also sets the guest address from the lease file, the 1Password agent socket as `IdentityAgent`, and `IdentityFile` as `ssh/key.pub`. `up` rewrites it on every start. The `~/.ssh/config` file must include `config.d/*`, as [SETUP.md](../SETUP.md) describes.

`destroy` removes the state folder, so the Tool Cache starts empty on the next `up`. The Workspace folder on the Mac is not touched.

## 5. Reading the code

### Evaluate an option value

This guide calls the following one-liner `$EX`. It evaluates the example Sandbox from the repo root and prints one expression from it:

```
$EX '<EXPR>'
```

Here `$EX` stands for:

```
nix eval --impure --json --expr 'let f = builtins.getFlake (toString ./.); c = (f.lib.mkSandbox (import ./templates/client/sandboxes/example-corp/example.nix)).nixosConfigurations.example-microvm.config; in <EXPR>'
```

`builtins.getFlake (toString ./.)` loads the framework repo as a flake. `mkSandbox` evaluates the example Sandbox. `.config` is the merged result from section 1, and `c` names it. `<EXPR>` is any Nix expression that reads `c`. `--json` prints plain values, such as strings, numbers and lists.

Examples, with the output they print:

```
$EX 'c.networking.hostName'              # "sandbox-example"
$EX 'c.microvm.mem'                      # 4096, MiB from memoryGiB * 1024
$EX 'c.services.tailscale.extraUpFlags'  # the flags that tailscale up receives
```

To read an option's description, use a copy of `$EX` with `.config` replaced by `.options` (so `c` holds the option declarations), and read the option's `description` field:

```
$EX 'c.virtualSandbox.resources.memoryGiB.description'   # "Memory in GiB."
```

### Find an option's docs

For NixOS options, search search.nixos.org/options. Each entry gives the type, the default and the description. For packages, use search.nixos.org/packages. This repo's own options are declared in `modules/base/options.nix`, and `$EX` shows their descriptions.

### Read a build error

- **Evaluation errors** start with `error:` and give a location, such as `at /nix/store/<hash>-source/modules/base/default.nix:46:3`. The path after `-source/` is the repo path. Open that file at that line.
- **Option errors** name the option. The fix is in the Sandbox file or in the module that sets the option.
- **Errors inside a call** are easier with `--show-trace`, which lists the calls that led to the error.
- **Build errors** name a derivation, such as `builder for '/nix/store/<hash>-<name>.drv' failed`. Run `nix log` with that path to read the build log.
- **New files are invisible to flakes until git tracks them.** A new Sandbox file must be added with `git add` before `nix build` or `up` can see it.

To check the framework itself, run `nix flake check` from the repo root.
