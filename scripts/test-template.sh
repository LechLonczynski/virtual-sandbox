#!/usr/bin/env bash
set -euo pipefail

REPO=$(git -C "$(dirname "$0")/.." rev-parse --show-toplevel)
TASKS="$REPO/tasks"
shellcheck -x "$TASKS/_lib.sh" "$TASKS/up" "$TASKS/down" "$TASKS/destroy" "$TASKS/status"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cp -R "$REPO/templates/client/." "$tmp/"
cd "$tmp"
git init -q
git add -A
nix flake lock --allow-dirty-locks --override-input virtual-sandbox "git+file://$REPO"
nix eval --json .#sandboxes.example | jq -e '.access.ssh and .access.tailscale and (.microvm.mac | test("^02(:[0-9a-f]{2}){5}$")) and (.ssh.key | test("^op://[^/]+/[^/]+$"))' >/dev/null
nix flake check --no-build
nix build --dry-run .#packages.aarch64-darwin.example-microvm
tasks_out=$(nix build --no-link --print-out-paths "$REPO#client-tasks")
status_out=$(XDG_STATE_HOME="$tmp/state" MISE_PROJECT_ROOT=$tmp "$tasks_out/bin/status" example)
grep -qx 'example microvm stopped' <<<"$status_out"

lib="$tasks_out/bin/_lib.sh"
leases="$tmp/leases"
cat >"$leases" <<'EOF'
{
	name=sandbox-example
	ip_address=192.168.64.9
	hw_address=1,2:50:d8:58:e0:98
	identifier=1,2:50:d8:58:e0:98
	lease=0x1
}
{
	name=sandbox-example
	ip_address=192.168.64.5
	hw_address=1,2:50:d8:58:e0:98
	identifier=1,2:50:d8:58:e0:98
	lease=0x2
}
{
	name=WINDOWS-0QTJGCK
	ip_address=192.168.64.2
	hw_address=1,ca:4b:fb:88:62:ad
	identifier=1,ca:4b:fb:88:62:ad
	lease=0x65ba3241
}
EOF
grep -qx '192.168.64.5' <<<"$(VIRTUAL_SANDBOX_DHCPD_LEASES=$leases bash -c "source '$lib'; lease_ip 02:50:d8:58:e0:98")"
grep -qx '1,2:a:0:33:9b:c' <<<"$(bash -c "source '$lib'; lease_id 02:0a:00:33:9b:0c")"
! VIRTUAL_SANDBOX_DHCPD_LEASES=$leases bash -c "source '$lib'; lease_ip 02:00:00:00:00:01" >/dev/null 2>&1

ssh-keygen -q -t ed25519 -N '' -f "$tmp/k"
mkdir -p "$tmp/bin"
touch "$tmp/op.args"
cat >"$tmp/bin/op" <<EOF
#!/usr/bin/env bash
echo "\$*" >>"$tmp/op.args"
case "\$*" in
*"item get I --vault V"*) cat "$tmp/k.pub" ;;
*"item get bad --vault V"*) echo "not a key" ;;
*) echo "[ERROR] item not found" >&2; exit 1 ;;
esac
EOF
chmod +x "$tmp/bin/op"
run_lib() { PATH="$tmp/bin:$PATH" bash -c "source '$lib'; \"\$@\"" _ "$@"; }
got=$(run_lib ssh_pubkey_file "$tmp/st" op://V/I)
[[ $got == "$tmp/st/ssh/key.pub" ]]
cmp -s "$got" "$tmp/k.pub"
grep -qxF 'item get I --vault V --fields label=public key' "$tmp/op.args"
if err=$(run_lib ssh_pubkey_file "$tmp/st" op://V/missing 2>&1); then
	echo "ssh_pubkey_file accepted a missing item" >&2
	exit 1
fi
grep -q 'cannot read the public key' <<<"$err"
if err=$(run_lib ssh_pubkey_file "$tmp/st" op://V/bad 2>&1); then
	echo "ssh_pubkey_file accepted an item without a public key" >&2
	exit 1
fi
grep -q 'does not hold an SSH public key' <<<"$err"
calls=$(cat "$tmp/op.args")
rc=0
run_lib op_public_key notaref >/dev/null 2>&1 || rc=$?
[[ $rc == 1 ]]
[[ $(cat "$tmp/op.args") == "$calls" ]]
