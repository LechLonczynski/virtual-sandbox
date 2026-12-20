# The Sandboxes of this Client: every .nix file in a Client folder here, for example
# sandboxes/<client>/<name>.nix. flake.nix reads this list. Only regular files are
# read; symlinks are skipped on purpose.
#
# HOW-TO: add a Sandbox
#   Create `sandboxes/<client>/<name>.nix` from `example-corp/example.nix`, `git add`
#   it, then run `mise run up <name> microvm`.
let
  entries = builtins.readDir ./.;

  clients = builtins.filter (name: entries.${name} == "directory") (builtins.attrNames entries);

  sandboxFiles =
    client:
    let
      files = builtins.readDir (./. + "/${client}");
      sandboxFile = name: files.${name} == "regular" && builtins.match ".*\\.nix" name != null;
    in
    map (name: ./. + "/${client}/${name}") (builtins.filter sandboxFile (builtins.attrNames files));
in
map import (builtins.concatMap sandboxFiles clients)
