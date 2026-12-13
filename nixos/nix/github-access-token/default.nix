{
  config,
  lib,
  ...
}:
{
  here.switch = {
    generate = true;
    default = true;
    description = lib.liuxu.mkOsDesc ''
      Authenticate Nix's GitHub requests with a read-only access token,
        so that flake updates do not run into the anonymous GitHub API rate limit.

      The token is stored as the vaultix secret `nix/github/accessToken` and
        is exposed to Nix through an include in `/etc/nix/nix.conf` at runtime.
    '';
  };

  here.apply = {
    vaultix = {
      secrets."nix/github/accessToken" = { };
      templates."nix/github/accessTokens.conf" = {
        # Every trusted user's Nix client parses `/etc/nix/nix.conf`, so the
        # included file must be readable without root.
        mode = "0444";
        content = "access-tokens = github.com=${config.vaultix.placeholder."nix/github/accessToken"}";
      };
    };

    nix.extraOptions = ''
      !include ${config.vaultix.templates."nix/github/accessTokens.conf".path}
    '';
  };
}
