{ config, pkgs, ... }:
let
  cfg = config.virtualSandbox;
  toml = pkgs.formats.toml { };
in
{
  environment.etc."mise/config.toml".source = toml.generate "mise-config.toml" {
    tools = {
      claude = "latest";
    }
    // cfg.agents;
  };

  environment.variables = {
    MISE_DATA_DIR = "${cfg.toolCache.mountPoint}/mise";
    MISE_CACHE_DIR = "${cfg.toolCache.mountPoint}/cache";
    MISE_YES = "1";
  };

  programs.bash.interactiveShellInit = ''
    eval "$(mise activate bash)"
  '';
}
