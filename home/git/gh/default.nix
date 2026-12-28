{
  lib,
  osConfig,
  pkgs,
  ...
}:
{
  here = {
    switch = {
      generate = true;
      default = true;
      description = lib.liuxu.mkHomeDesc ''
        GitHub CLI (`gh`), authenticated from the vaultix-managed
          `github/cli/token` secret.

        The wrapper exports `GH_TOKEN` from the secret when the variable is
          not already set, so humans, agents and spawned tools share one
          declarative credential.
      '';
    };

    apply =
      let
        envFile = osConfig.liuxu.nixos.github-cli.environmentFile or null;
        gh =
          if envFile == null then
            pkgs.gh
          else
            pkgs.symlinkJoin {
              name = "gh-${pkgs.gh.version}";
              paths = [ pkgs.gh ];
              nativeBuildInputs = [ pkgs.makeWrapper ];
              meta = pkgs.gh.meta // {
                mainProgram = "gh";
              };
              postBuild = ''
                wrapProgram $out/bin/gh --run ${lib.escapeShellArg ''
                  if [ -z "''${GH_TOKEN:-}" ] && [ -r ${envFile} ]; then
                    set -a
                    . ${envFile}
                    set +a
                  fi
                ''}
              '';
            };
      in
      {
        programs.gh = {
          enable = true;
          package = gh;
          settings.git_protocol = "ssh";
          gitCredentialHelper.enable = true;
        };
      };
  };
}
