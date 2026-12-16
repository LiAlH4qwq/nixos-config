{ pkgs, sable-input }:
sable-input.packages.${pkgs.stdenv.hostPlatform.system}.sable-unwrapped.overrideAttrs (old: {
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
})
