# The Sandboxes of this Client, one Sandbox file per entry. flake.nix reads this list.
#
# HOW-TO: add a Sandbox
#   Copy example.nix to a new file, for example `my-agent.nix`. Change its `name`
#   and values, then add `(import ./my-agent.nix)` to the list below. Then run
#   `mise run up my-agent microvm`.
[ (import ./example.nix) ]
