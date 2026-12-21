#!/usr/bin/env bash
# Helpers for the local Sandbox tasks. Sourced by the tasks, not executed.
#
# tasks/default.nix packages this file with the tasks. A Client repo runs them
# through `nix run` from its mise.toml.
#
# These run on the Mac only. They read the VM state from vfkit's REST API on a Unix
# socket, read the Sandbox data from the Client flake, find the guest's address in
# the Mac's DHCP lease file and write the SSH config. Nothing here runs inside the guest.
#
# Who reads it: anyone changing how the tasks find, start or reach a Sandbox.
set -euo pipefail

# The Mac's DHCP lease database. The variable lets the tests point at a fixture.
DHCPD_LEASES=${VIRTUAL_SANDBOX_DHCPD_LEASES:-/var/db/dhcpd_leases}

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

# The 1Password SSH agent socket. A Sandbox entry with a guest IP points IdentityAgent
# here, so only that host's keys come from 1Password.
op_agent_sock() {
	printf '%s\n' "$HOME/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
}

# The lease file writes each MAC octet without its leading zero, and prefixes the
# client identifier type: `02:4a:0a:33:9b:0c` is recorded as `1,2:4a:a:33:9b:c`.
lease_id() {
	local o out=""
	local -a octets
	IFS=: read -r -a octets <<<"$1"
	for o in "${octets[@]}"; do
		out+=$(printf ':%x' "0x$o")
	done
	printf '1,%s\n' "${out#:}"
}

# Prints `<lease stamp> <ip>` of the newest record for the MAC, rc 1 when there is none.
# The stamp is the lease expiry in hex; a new DHCP ACK rewrites it.
lease_record() {
	local id best="" best_stamp=-1 stamp ip
	id=$(lease_id "$1")
	[[ -r $DHCPD_LEASES ]] || return 1
	while read -r stamp ip; do
		if ((stamp > best_stamp)); then
			best_stamp=$stamp
			best="$stamp $ip"
		fi
	done < <(awk -v id="$id" '
		function value(s) { sub(/^[^=]*=/, "", s); return s }
		{ line = $0; sub(/^[ \t]+/, "", line) }
		line ~ /^\{/ { ip = ""; stamp = ""; hit = 0; next }
		line ~ /^\}/ { if (hit && stamp != "") print stamp, ip; next }
		line ~ /^ip_address=/ { ip = value(line) }
		line ~ /^lease=/ { stamp = value(line) }
		line ~ /^(hw_address|identifier)=/ { if (value(line) == id) hit = 1 }
	' "$DHCPD_LEASES")
	[[ -n $best ]] || return 1
	printf '%s\n' "$best"
}

lease_ip() {
	local rec
	rec=$(lease_record "$1") || return 1
	printf '%s\n' "${rec#* }"
}

# Waits for a lease record for the MAC that differs from `old`, the newest record
# before this boot, and prints its IP. Returns 1 when vfkit exits or the deadline passes.
wait_lease() {
	local mac=$1 old=$2 pid=$3 deadline=$4 rec
	while :; do
		rec=$(lease_record "$mac" || true)
		if [[ -n $rec && $rec != "$old" ]]; then
			printf '%s\n' "${rec#* }"
			return 0
		fi
		if ! kill -0 "$pid" 2>/dev/null; then
			echo "error: vfkit exited before $mac got a DHCP lease; lease file: $DHCPD_LEASES" >&2
			return 1
		fi
		if ((SECONDS >= deadline)); then
			echo "error: no DHCP lease for $mac in $DHCPD_LEASES within 5 minutes" >&2
			return 1
		fi
		sleep 1
	done
}

# Prints the public key of the 1Password SSH Key item named by <ref>, op://<vault>/<item>.
# The key is public, so `op` reads it directly and fnox is not involved.
op_public_key() {
	local ref=$1 key
	[[ $ref =~ ^op://([^/]+)/([^/]+)$ ]] || return 1
	key=$(op item get "${BASH_REMATCH[2]}" --vault "${BASH_REMATCH[1]}" --fields 'label=public key') || return 1
	key=${key%"${key##*[![:space:]]}"}
	[[ -n $key ]] || return 1
	printf '%s\n' "$key"
}

# Writes the public key of the item named by <ref> to <state>/ssh/key.pub and prints
# the path. ssh-keygen rejects an item that holds something other than a public key.
ssh_pubkey_file() {
	local state=$1 ref=$2 key file
	key=$(op_public_key "$ref") || die "cannot read the public key of $ref from 1Password; unlock 1Password and check that the item exists and is an SSH Key"
	rm -rf "$state/ssh"
	umask 077
	mkdir -p "$state/ssh"
	file="$state/ssh/key.pub"
	printf '%s\n' "$key" >"$file"
	ssh-keygen -lf "$file" >/dev/null 2>&1 || die "$ref does not hold an SSH public key"
	printf '%s\n' "$file"
}

# Writes the host entry for `ssh <hostname>`. Host key checking is off and known
# hosts go to /dev/null. With a guest IP, the entry connects to that address and
# offers only the given public keys, which the 1Password agent signs with.
# `~/.ssh/config` loads these files through `Include config.d/*`, see the framework
# repository's SETUP.md (section 10).
write_ssh_config() {
	local sandbox=$1 hostname=$2 user=$3 ip=${4:-} dir="$HOME/.ssh/config.d" pubfile
	(umask 077 && mkdir -p "$dir")
	{
		echo "Host $hostname"
		echo "  User $user"
		if [[ -n $ip ]]; then
			echo "  HostName $ip"
			echo "  IdentityAgent \"$(op_agent_sock)\""
			echo "  IdentitiesOnly yes"
			for pubfile in "${@:5}"; do
				echo "  IdentityFile $pubfile"
			done
		fi
		echo "  StrictHostKeyChecking no"
		echo "  UserKnownHostsFile /dev/null"
	} >"$dir/virtual-sandbox-$sandbox"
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

# The deadline is a $SECONDS value. Returns 1 when vfkit exits or the deadline passes.
wait_ssh_port() {
	local host=$1 pid=$2 deadline=$3
	until nc -z -G 5 "$host" 22 >/dev/null 2>&1; do
		kill -0 "$pid" 2>/dev/null || return 1
		if ((SECONDS >= deadline)); then
			echo "error: $host did not accept SSH within 5 minutes" >&2
			return 1
		fi
		sleep 2
	done
}

tailnet_has_peer() {
	local host=$1
	tailscale status --json | jq -e --arg h "$host." 'any(.Peer[]?; .DNSName | startswith($h))' >/dev/null
}
