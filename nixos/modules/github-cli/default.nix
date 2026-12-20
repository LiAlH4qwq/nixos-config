{ config, lib, ... }:
let
  desc = lib.liuxu.mkOsDesc;
in
{
  here = {
    switch = {
      generate = true;
      default = true;
      description = desc ''
        Vaultix secret and environment file for the GitHub CLI (`gh`).

        The token is stored as the vaultix secret `github/cli/token` and is
          exposed to the user and automation through the `github-cli/env`
          template. Never write the token into the Nix store.
      '';
      premise = {
        scope = "home";
        path = [
          "git"
          "gh"
        ];
      };
    };

    options.environmentFile = lib.mkOption {
      type = with lib.types; nullOr singleLineStr;
      readOnly = true;
      default = config.vaultix.templates."github-cli/env".path or null;
      description = desc ''
        Environment file containing `GH_TOKEN` for systemd services
          (`EnvironmentFile=`) and other automation.

        It is group-readable by `users` (mode 0440); system services running
          as a non-root user outside that group must use `LoadCredential=` or
          run as root instead.
      '';
    };

    apply = {
      vaultix = {
        secrets."github/cli/token" = { };
        templates."github-cli/env" = {
          mode = "0440";
          group = config.users.groups.users.name;
          content = "GH_TOKEN=${config.vaultix.placeholder."github/cli/token"}\n";
        };
      };
    };
  };
}
