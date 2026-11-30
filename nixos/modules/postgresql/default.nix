{ lib, ... }:
{
  imports = [
    (lib.mkAliasOptionModule
      [
        "liuxu"
        "nixos"
        "postgresql"
      ]
      [
        "services"
        "postgresql"
      ]
    )
  ];

  here = {
    switch.premise = {
      any = [
        "discourse"
        "misskey"
      ];
    };
    apply = {
      preservation.preserveAt.persist.directories = [
        {
          directory = "/var/lib/postgresql";
          user = "postgres";
          group = "postgres";
          mode = "0700";
        }
      ];
    };
  };
}
