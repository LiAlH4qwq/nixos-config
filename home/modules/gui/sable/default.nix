# Sable Next, a Matrix client.
# Source: https://github.com/SableClient/sable-next
{ inputs, pkgs, ... }:
{
  here = {
    switch = {
      generate = true;
      default = true;
      premise = [ "gui" ];
    };
    apply =
      let
        system = pkgs.stdenv.hostPlatform.system;

        sable-unwrapped = inputs.sable.packages.${system}.sable-unwrapped.overrideAttrs (old: {
          # sable-next 3396587 updated Cargo.lock and pnpm-lock.yaml without
          # refreshing the vendored hashes declared in
          # packaging/nix/unwrapped.nix.
          cargoDeps = pkgs.rustPlatform.fetchCargoVendor {
            inherit (old) src;
            hash = "sha256-p1bzXfxIZ92T39CD2kqoRe2WPQwV2vY/Z6rIcpLkpE8=";
          };
          pnpmDeps = pkgs.fetchPnpmDeps {
            inherit (old) pname version src;
            pnpm = pkgs.pnpm_12;
            fetcherVersion = 4;
            hash = "sha256-fuQK7EGMOcXIyt33ZhvgIwQ7C6xMZkoHayOpt6pQOqI=";
          };
        });

        sable = inputs.sable.packages.${system}.sable-desktop.override { inherit sable-unwrapped; };
      in
      {
        home.packages = [ sable ];

        # Electron keeps the login (localStorage/IndexedDB) and the desktop
        # settings in userData, and the native core keeps its database in the
        # XDG data home; both live under the stable build's app id.
        liuxu.home.preservation.directories = [
          {
            directory = ".config/moe.sable.client.electron";
            mode = "0700";
          }
          {
            directory = ".local/share/moe.sable.client";
            mode = "0700";
          }
        ];
      };
  };
}
