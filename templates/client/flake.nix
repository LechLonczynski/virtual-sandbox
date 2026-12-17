{
  description = "Client repository with Sandbox definitions";

  inputs.virtual-sandbox.url = "github:OWNER/virtual-sandbox";

  outputs =
    { virtual-sandbox, ... }:
    let
      lib = virtual-sandbox.inputs.nixpkgs.lib;
    in
    lib.foldl' lib.recursiveUpdate { } (map virtual-sandbox.lib.mkSandbox (import ./sandboxes));
}
