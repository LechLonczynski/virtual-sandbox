# Agent and CLI tools on the guest, installed through mise, a tool version
# manager like asdf or nvm.
#
# mise installs a tool the first time it is used, not at boot. Installs go to
# the Tool Cache, so they survive `down` and `up`. `destroy` removes them.
#
# Who reads it: anyone adding an agent or CLI tool, or changing the shell.
{ config, pkgs, ... }:
let
  cfg = config.virtualSandbox;
  toml = pkgs.formats.toml { };
in
{
  # HOW-TO: add an agent or CLI tool via mise
  #   Add `name = "version";` to `agents` in the Sandbox file, for example
  #   `agents = { node = "22"; };`. An entry named `claude` in `agents` replaces
  #   the `claude` default below. Nix writes this file at build time, so apply
  #   the change with `down` and `up`.
  environment.etc."mise/config.toml".source = toml.generate "mise-config.toml" {
    tools = {
      claude = "latest";
    }
    // cfg.agents;
  };

  # Environment for user sessions. systemd services do not get these. Rex panes
  # read their own copy from `services.rex.environment` (rex.nix).
  # MISE_YES=1 answers mise's prompts with yes, so a first-use install never waits.
  environment.variables = {
    MISE_DATA_DIR = "${cfg.toolCache.mountPoint}/mise";
    MISE_CACHE_DIR = "${cfg.toolCache.mountPoint}/cache";
    MISE_YES = "1";
  };

  # HOW-TO: change the interactive shell
  #   Bash lines here run in every interactive bash shell on the guest. Put
  #   aliases, prompt settings and shell functions here. The `mise activate`
  #   line sets up mise in each shell. Apply changes with `down` and `up`.
  programs.bash.interactiveShellInit = ''
    eval "$(mise activate bash)"
  '';
}
