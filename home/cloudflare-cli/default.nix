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
        Cloudflare CLIs (`wrangler` and `flarectl`), authenticated from the
          vaultix-managed `cloudflare/cli/apiToken` secret.

        The wrappers export `CLOUDFLARE_API_TOKEN` and the account ID from the
          secret when the variable is not already set, so humans, agents and
          spawned tools share one declarative credential.
      '';
    };

    apply =
      let
        envFile = osConfig.liuxu.nixos.cloudflare-cli.environmentFile or null;
        mkWrapped =
          name: pkg:
          if envFile == null then
            pkg
          else
            pkgs.symlinkJoin {
              name = "${name}-wrapped";
              paths = [ pkg ];
              nativeBuildInputs = [ pkgs.makeWrapper ];
              postBuild = ''
                wrapProgram $out/bin/${name} --run ${lib.escapeShellArg ''
                  if [ -z "''${CLOUDFLARE_API_TOKEN:-}" ] && [ -r ${envFile} ]; then
                    set -a
                    . ${envFile}
                    set +a
                  fi
                ''}
              '';
            };
      in
      {
        home.packages = [
          (mkWrapped "wrangler" pkgs.wrangler)
          (mkWrapped "flarectl" pkgs.flarectl)
        ];
      };
  };
}
