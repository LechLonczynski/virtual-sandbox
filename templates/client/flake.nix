# The Client's flake: turns the Sandbox list in sandboxes/ into VM definitions.
# Nix in IaC terms: a flake is a Nix project with a lockfile (flake.lock), like a
# Terraform root module with its .terraform.lock.hcl. `inputs` name the other
# repos it uses, and `outputs` are what it builds.
#
# Who reads it: anyone who wants to see how a Sandbox becomes a VM. Add Sandboxes
# in sandboxes/<client>/.
{
  description = "Client repository with Sandbox definitions";

  inputs.virtual-sandbox.url = "github:LechLonczynski/virtual-sandbox";

  outputs =
    { virtual-sandbox, ... }:
    let
      lib = virtual-sandbox.inputs.nixpkgs.lib;
      defs = import ./sandboxes;
      names = map (d: d.name) defs;
    in
    assert lib.assertMsg (names == lib.unique names) "sandboxes: duplicate Sandbox name";
    # The framework's task apps are re-exported so `nix run .#up` works in this repo.
    # mkSandbox runs once for each Sandbox file. The results are merged into one set of outputs.
    lib.recursiveUpdate { inherit (virtual-sandbox) apps; } (
      lib.foldl' lib.recursiveUpdate { } (map virtual-sandbox.lib.mkSandbox defs)
    );
}
