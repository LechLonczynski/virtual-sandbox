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
nix eval --json .#sandboxes.example
nix flake check --no-build
nix build --dry-run .#packages.aarch64-darwin.example-microvm
tasks_out=$(nix build --no-link --print-out-paths "$REPO#client-tasks")
status_out=$(XDG_STATE_HOME="$tmp/state" MISE_PROJECT_ROOT=$tmp "$tasks_out/bin/status" example)
grep -qx 'example microvm stopped' <<<"$status_out"
