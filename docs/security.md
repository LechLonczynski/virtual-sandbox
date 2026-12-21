# Security

## Threat model

- **The agent is untrusted.** An agent inside a Sandbox may be wrong, manipulated by content it reads, or hostile. The Sandbox boundary is the control: the agent runs as a non-root user in a separate VM.
- **Egress is open.** A Sandbox has unrestricted outbound internet access (vfkit NAT). Nothing prevents an agent from sending data out. Tailscale needs outbound access, so no egress filter is applied.
- **Isolation per Client.** Each Client has its own Sandbox definition, its own VM, its own Workspace, its own Tool Cache and its own Bootstrap Secret. Client repositories are private and separate from this repository.
- **Tailnet reach is limited.** With `access.tailscale` on (the default), a Sandbox is tagged `tag:sandbox` and can reach nothing on the tailnet. Only the user can reach its SSH port (see [tailnet-policy.md](tailnet-policy.md)).
- **Rex over the tailnet.** Port 443 on each Sandbox node is Rex, identified by tailnet login; admitted callers run commands as the Sandbox user. The tailnet policy is the only gate, so keep `tag:sandbox:443` restricted to the user.
- **Tailscale state persists, logins do not.** With `access.tailscale` on (the default), the tailscaled state survives a restart. The root filesystem is ephemeral. The Workspace, the Tool Cache and the tailscaled state (node identity only, no user logins) survive a restart. The Tool Cache never holds user credentials.
- **Local SSH on the VM network.** With `access.ssh` on (the default), sshd listens on the vfkit NAT interface. The Mac and any other VM on the Mac's shared network (192.168.64.0/24 by default) can reach port 22; the only gate is the public key of the 1Password item the Sandbox file names, which `up` passes to the guest at boot. Password and root logins are off. Host keys are new each boot and `up` disables host-key checking for the alias: accepted, because a process able to spoof addresses on that network already controls the Mac. The private key never leaves 1Password; `ssh` uses the 1Password agent for the Sandbox host only.

## Bootstrap Secret exposure

The Bootstrap Secret is the only credential delivered automatically. Its exposure is limited as follows:

- **Source:** the Mac reads it from 1Password with `fnox` when the Sandbox starts. It is not stored in any repository or in the Nix store.
- **Host copy:** `up` writes it to a directory in the Sandbox state folder. The directory is mode 0700 and the file is mode 0400. The directory is deleted once the node has joined the tailnet, on `down`, and on a failed `up`.
- **Guest access:** the directory is shared into the guest as a virtiofs share mounted at `/run/bootstrap`. vfkit cannot make a share read-only on the host, so the read-only mount (`ro`) is enforced only in the guest. A process on the host can still change the file while the share exists.
- **Node key at rest:** the tailnet node private key lives in the Tool Cache image under `~/.local/state/virtual-sandbox/<name>/` on the Mac. Anyone who can read it can impersonate that Sandbox node (`tag:sandbox`, which reaches nothing). `destroy` removes the node.
- **Reusable key:** a leaked key can join the tailnet as `tag:sandbox` until it expires or is revoked in the admin console. Revoke and replace the key if the host copy or the 1Password item may have been exposed.

A Sandbox with `access.tailscale.enable = false` has no Bootstrap Secret. With `access.ssh` on, the Bootstrap share also carries the SSH public key, which is not secret.

## Exec-on-host residual risk (accepted)

The Workspace is shared live, read-write, between the Mac and the Sandbox. An agent can therefore write files that the Mac later executes when the user works in the Workspace on the host:

- `.git/hooks/*` and `.git/config` (git runs hooks and configured commands),
- `mise.toml` and `.envrc` (mise and direnv run their contents),
- any script the user runs from the Workspace.

No guard is applied on the host. This is an accepted risk: the user inspects changes to these files before running any host tool in the Workspace (for example `git diff` on `.git/config`, `.git/hooks/`, `mise.toml` and `.envrc`). Running host tools against a Workspace the agent has modified is outside the Sandbox boundary.
