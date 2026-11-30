{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    (lib.mkAliasOptionModule
      [
        "liuxu"
        "nixos"
        "misskey"
        "service"
      ]
      [
        "services"
        "misskey"
      ]
    )
  ];

  here.switch.generate = true;

  config =
    let
      cfg = config.liuxu.nixos.misskey;
      service = cfg.service;

      host = lib.head (
        lib.splitString "/" (lib.removePrefix "https://" (lib.removePrefix "http://" service.settings.url))
      );
    in
    lib.mkIf cfg.enable {
      services.misskey = {
        enable = true;
        settings.address = lib.mkDefault "127.0.0.1";
      };

      systemd.services.misskey.preStart = lib.mkAfter (
        lib.concatStringsSep "\n" (
          lib.optional (service.database.passwordFile != null) ''
            ${pkgs.replace-secret}/bin/replace-secret '@DATABASE_PASSWORD@' ${lib.escapeShellArg service.database.passwordFile} /run/misskey/default.json
          ''
          ++ lib.optional (service.redis.passwordFile != null) ''
            ${pkgs.replace-secret}/bin/replace-secret '@REDIS_PASSWORD@' ${lib.escapeShellArg service.redis.passwordFile} /run/misskey/default.json
          ''
          ++ lib.optional (service.meilisearch.keyFile != null) ''
            ${pkgs.replace-secret}/bin/replace-secret '@MEILISEARCH_KEY@' ${lib.escapeShellArg service.meilisearch.keyFile} /run/misskey/default.json
          ''
        )
      );

      liuxu.nixos.caddy = {
        enable = true;
        virtualHosts.misskey = {
          hostName = host;
          extraConfig = ''
            reverse_proxy 127.0.0.1:${service.settings.port} {
              header_up X-Forwarded-For {http.request.header.CF-Connecting-IP}
              header_up X-Forwarded-Proto {scheme}
            }
          '';
        };
      };

      users.users.misskey = {
        isSystemUser = true;
        group = "misskey";
        home = "/var/lib/misskey";
      };
      users.groups.misskey = { };

      users.users.meilisearch = lib.mkIf service.meilisearch.createLocally {
        isSystemUser = true;
        group = "meilisearch";
        home = "/var/lib/meilisearch";
      };
      users.groups.meilisearch = lib.mkIf service.meilisearch.createLocally { };

      systemd.services.meilisearch.serviceConfig = lib.mkIf service.meilisearch.createLocally {
        User = "meilisearch";
        Group = "meilisearch";
      };

      preservation.preserveAt.persist.directories = [
        {
          directory = "/var/lib/private/misskey";
          user = "misskey";
          group = "misskey";
          mode = "0700";
          parent.mode = "0700";
        }
      ]
      ++ lib.optionals service.redis.createLocally [
        {
          directory = "/var/lib/redis-misskey";
          user = "redis-misskey";
          group = "redis-misskey";
          mode = "0700";
        }
      ]
      ++ lib.optionals service.meilisearch.createLocally [
        {
          directory = "/var/lib/private/meilisearch";
          user = "meilisearch";
          group = "meilisearch";
          mode = "0700";
          parent.mode = "0700";
        }
      ];
    };
}
