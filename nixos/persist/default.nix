{
  config,
  inputs,
  lib,
  ...
}:
{
  here = { };
  imports = [ inputs.preservation.nixosModules.default ];

  preservation = {
    enable = lib.mkDefault true;
    preserveAt.persist = {
      persistentStoragePath = "/persist";
      commonMountOptions = [
        "x-gvfs-hide"
        "x-gdu.hide"
      ];
      directories = [
        # systemd keeps state here that has to survive the ephemeral root:
        # `credential.secret` (the host key that encrypted credentials are
        # sealed with; systemd refuses to use a host key on a temporary file
        # system, which breaks every host/TPM-sealed user credential) and the
        # timer stamps. Coredumps are included as well.
        "/var/lib/systemd"
      ];
      # Additonally, modules may define persistent dirs/files is its configs.
      files = [
        {
          file = "/etc/ssh/ssh_host_ed25519_key";
          how = "symlink";
          configureParent = true;
        }
      ];
      users = config.home-manager.users |> builtins.mapAttrs (_: cfg: cfg.liuxu.home.preservation);
    };
  };
}
