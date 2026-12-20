#!/usr/bin/env bash
# Helpers for the local Sandbox tasks. Sourced by the tasks, not executed.
#
# tasks/default.nix packages this file with the tasks. A Client repo runs them
# through `nix run` from its mise.toml.
#
# These run on the Mac only. They read the VM state from vfkit's REST API on a Unix
# socket, read the Sandbox data from the Client flake, and write the SSH config.
# Nothing here runs inside the guest.
#
# Who reads it: anyone changing how the tasks find, start or reach a Sandbox.
set -euo pipefail

die() {
	echo "error: $*" >&2
	exit 1
}

check_sandbox() {
	[[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]] || die "invalid sandbox name: $1"
}

check_target() {
	[[ $1 == microvm ]] || die "target not available: $1"
}

sb_meta() {
	nix eval --json "${MISE_PROJECT_ROOT:?}#sandboxes.$1"
}

meta_get() {
	jq -r "$2" <<<"$1"
}

# Without the socket path, Rex's ssh:// transport starts the login user's personal server on the guest.
# The socket path selects the boot-time system server (services.rex) and starts nothing.
rex_address() {
	printf 'ssh://%s@%s/run/rex/server.sock\n' "$1" "$2"
}

# Empty when Tailscale is not running or reports no MagicDNS suffix.
tailnet_suffix() {
	tailscale status --json 2>/dev/null | jq -r '.MagicDNSSuffix // empty' 2>/dev/null || true
}

# Serve runs on the guest's own tailnet node, so this address also works from Rex for iOS.
rex_https_address() {
	local suffix
	suffix=$(tailnet_suffix)
	[[ -n $suffix ]] || return 1
	printf 'https://%s.%s\n' "$1" "$suffix"
}

state_root() {
	printf '%s\n' "${XDG_STATE_HOME:-$HOME/.local/state}/virtual-sandbox"
}

state_dir() {
	printf '%s/%s\n' "$(state_root)" "$1"
}

target_running() {
	local sandbox=$1 target=$2 sock state
	check_target "$target"
	sock="$(state_dir "$sandbox")/control.sock"
	[[ -S $sock ]] || return 1
	state=$(curl -fsS --max-time 5 --unix-socket "$sock" http://vfkit/vm/state | jq -r '.state') || return 1
	[[ $state == VirtualMachineStateRunning ]]
}

vfkit_pid_alive() {
	local pid comm
	pid=$(cat "$(state_dir "$1")/vfkit.pid" 2>/dev/null || true)
	[[ $pid =~ ^[0-9]+$ ]] || return 1
	kill -0 "$pid" 2>/dev/null || return 1
	comm=$(ps -p "$pid" -o comm= 2>/dev/null || true)
	[[ $comm == "microvm@sandbox-$1" || $comm == *vfkit* ]] || return 1
	printf '%s\n' "$pid"
}

# Writes the host entry for `ssh <hostname>`. Host key checking is off and known
# hosts go to /dev/null. `~/.ssh/config` loads these files through
# `Include config.d/*`, see the framework repository's SETUP.md (section 10).
write_ssh_config() {
	local sandbox=$1 hostname=$2 user=$3 dir="$HOME/.ssh/config.d"
	(umask 077 && mkdir -p "$dir")
	cat >"$dir/virtual-sandbox-$sandbox" <<EOF
Host $hostname
  User $user
  StrictHostKeyChecking no
  UserKnownHostsFile /dev/null
EOF
}

child_pid() {
	local i pid
	for ((i = 0; i < 50; i++)); do
		pid=$(pgrep -P "$1" | head -n 1 || true)
		if [[ -n $pid ]]; then
			printf '%s\n' "$pid"
			return 0
		fi
		kill -0 "$1" 2>/dev/null || return 1
		sleep 0.2
	done
	return 1
}

wait_tailnet() {
	local host=$1 pid=$2 deadline=$((SECONDS + 300))
	until nc -z -G 5 "$host" 22 >/dev/null 2>&1; do
		kill -0 "$pid" 2>/dev/null || return 1
		if ((SECONDS >= deadline)); then
			echo "error: $host did not accept SSH on the tailnet within 5 minutes" >&2
			return 1
		fi
		sleep 2
	done
}

tailnet_has_peer() {
	local host=$1
	tailscale status --json | jq -e --arg h "$host." 'any(.Peer[]?; .DNSName | startswith($h))' >/dev/null
}
