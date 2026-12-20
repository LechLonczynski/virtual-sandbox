# The Mac-side Sandbox tasks, built as one package.
# Nix in IaC terms: a derivation is a build recipe whose result is an immutable
# directory in the Nix store, like a versioned release artifact. Each task is a
# program in that directory, so `nix run` starts the exact version pinned by the
# Client's flake.lock.
#
# Who reads it: anyone changing how the tasks are packaged or what they can call.
{ pkgs }:
let
  lib = pkgs.lib;
  tasks = [
    "up"
    "down"
    "destroy"
    "status"
  ];
in
pkgs.stdenvNoCC.mkDerivation {
  name = "client-tasks";
  src = ./.;
  dontBuild = true;
  nativeBuildInputs = [ pkgs.makeWrapper ];

  # `destroy` calls `down` through `dirname "$0"`, so `_lib.sh` and every task
  # stay together in $out/bin. wrapProgram keeps each task at that path.
  installPhase = ''
    runHook preInstall

    mkdir -p $out/bin
    cp _lib.sh $out/bin/
    install -m 0755 ${lib.concatStringsSep " " tasks} $out/bin/
    patchShebangs $out/bin
    ${lib.concatMapStrings (t: ''
      wrapProgram $out/bin/${t} --prefix PATH : ${lib.makeBinPath [ pkgs.jq ]}
    '') tasks}

    runHook postInstall
  '';
}
