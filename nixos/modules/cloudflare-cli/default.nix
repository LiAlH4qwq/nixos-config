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
        Vaultix secret and environment file for the Cloudflare CLIs
          (`wrangler` and `flarectl`).

        The API token is stored as the vaultix secret
          `cloudflare/cli/apiToken` and is exposed to the user and automation
          through the `cloudflare-cli/env` template. Never write the token into
          the Nix store.
      '';
      premise = {
        scope = "home";
        path = [ "cloudflare-cli" ];
      };
    };

    options = {
      accountId = lib.mkOption {
        type = with lib.types; nullOr singleLineStr;
        default = null;
        example = "0123456789abcdef0123456789abcdef";
        description = desc ''
          Cloudflare account ID exported as `CLOUDFLARE_ACCOUNT_ID` and
            `CF_ACCOUNT_ID`.

          Leave `null` when the token is only used against a single zone; set
            it for `wrangler` operations and account-scoped `flarectl`
            commands that expect an account context.
        '';
      };

      environmentFile = lib.mkOption {
        type = with lib.types; nullOr singleLineStr;
        readOnly = true;
        default = config.vaultix.templates."cloudflare-cli/env".path or null;
        description = desc ''
          Environment file containing `CLOUDFLARE_API_TOKEN`, `CF_API_TOKEN`
            and (when {option}`accountId` is set) the account ID variables.

          It is group-readable by `users` (mode 0440); system services running
            as a non-root user outside that group must use `LoadCredential=`
            or run as root instead.
        '';
      };
    };

    apply =
      let
        cfg = config.liuxu.nixos.cloudflare-cli;
        token = config.vaultix.placeholder."cloudflare/cli/apiToken";
      in
      {
        vaultix = {
          secrets."cloudflare/cli/apiToken" = { };
          templates."cloudflare-cli/env" = {
            mode = "0440";
            group = config.users.groups.users.name;
            content =
              lib.concatStringsSep "\n" (
                [
                  "CLOUDFLARE_API_TOKEN=${token}"
                  "CF_API_TOKEN=${token}"
                ]
                ++ lib.optionals (cfg.accountId != null) [
                  "CLOUDFLARE_ACCOUNT_ID=${cfg.accountId}"
                  "CF_ACCOUNT_ID=${cfg.accountId}"
                ]
              )
              + "\n";
          };
        };
      };
  };
}
