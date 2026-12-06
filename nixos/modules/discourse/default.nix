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
        "discourse"
        "service"
      ]
      [
        "services"
        "discourse"
      ]
    )
  ];

  here = {
    switch.generate = true;
    options =
      let
        desc = lib.liuxu.mkOsDesc;
      in
      {
        defaultAvatar = lib.mkOption {
          type = lib.types.nullOr lib.types.path;
          default = null;
          description = desc ''
            Default avatar image uploaded and used for users without an avatar.
            `null` leaves the current default avatars untouched.
          '';
        };
        nginxPort = lib.mkOption {
          type = lib.types.port;
          default = 8080;
          description = desc ''
            Local port the internal nginx listens on for Discourse.
            Caddy terminates TLS and reverse-proxies to this port.
          '';
        };
        redisPort = lib.mkOption {
          type = lib.types.port;
          default = 6380;
          description = desc ''
            Local port of the dedicated Discourse Redis instance.
          '';
        };
        smtp = lib.mkOption {
          type = lib.types.submodule {
            options = {
              serverAddress = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = desc ''
                  Address of the outgoing SMTP relay used to send mail.
                  `null` leaves outgoing mail unconfigured.
                '';
              };
              port = lib.mkOption {
                type = lib.types.port;
                default = 587;
                description = desc "Port of the outgoing SMTP relay.";
              };
              username = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = desc "Username for outgoing SMTP authentication.";
              };
              passwordFile = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = desc ''
                  File containing the outgoing SMTP password.
                  This must be a runtime path string, not a Nix path.
                '';
              };
              fromAddress = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = desc ''
                  From address used for essential system mail.
                  `null` keeps the upstream hostname-based default.
                '';
              };
              authentication = lib.mkOption {
                type = lib.types.nullOr (
                  lib.types.enum [
                    "plain"
                    "login"
                    "cram_md5"
                  ]
                );
                default = "plain";
                description = desc "Outgoing SMTP authentication method.";
              };
              enableStartTLSAuto = lib.mkOption {
                type = lib.types.bool;
                default = true;
                description = desc "Whether to negotiate STARTTLS on the outgoing SMTP connection.";
              };
              forceTLS = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = desc "Force implicit TLS (RFC 8314) instead of STARTTLS.";
              };
            };
          };
          default = { };
          description = desc "Send-only SMTP relay configuration for Discourse.";
        };
      };
    apply =
      let
        cfg = config.liuxu.nixos.discourse;
        service = cfg.service;
      in
      {
        services.discourse = {
          enable = true;
          nginx.enable = true;
          enableACME = false;
          sslCertificate = null;
          sslCertificateKey = null;
          database.ignorePostgresqlVersion = true;
          plugins = [ pkgs.discourse-liuxu ];
          backendSettings.redis_port = cfg.redisPort;
          secretKeyBaseFile = config.vaultix.secrets."discourse/secretKeyBase".path;
          admin.passwordFile = config.vaultix.secrets."discourse/adminPassword".path;
          siteSettings.security.force_https = lib.mkForce true;
          mail.outgoing = lib.mkIf (cfg.smtp.serverAddress != null) {
            inherit (cfg.smtp)
              serverAddress
              port
              username
              passwordFile
              authentication
              enableStartTLSAuto
              forceTLS
              ;
          };
          mail.notificationEmailAddress = lib.mkIf (cfg.smtp.fromAddress != null) cfg.smtp.fromAddress;
        };
        services.nginx.recommendedProxySettings = lib.mkForce false;
        services.nginx.appendHttpConfig = ''
          proxy_redirect off;
          proxy_http_version 1.1;
          proxy_set_header Connection "";
          proxy_set_header Host $host;
          proxy_set_header X-Real-IP $remote_addr;
          proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
          proxy_set_header X-Forwarded-Proto https;
          proxy_set_header X-Forwarded-Host $host;
          proxy_set_header X-Forwarded-Server $hostname;
        '';
        services.nginx.virtualHosts.${service.hostname} = {
          listen = lib.mkForce [
            {
              addr = "127.0.0.1";
              port = cfg.nginxPort;
              ssl = false;
            }
          ];
          enableACME = lib.mkForce false;
          forceSSL = lib.mkForce false;
          onlySSL = lib.mkForce false;
        };
        liuxu.nixos.caddy = {
          enable = true;
          virtualHosts.discourse = {
            hostName = service.hostname;
            extraConfig = ''
              reverse_proxy 127.0.0.1:${cfg.nginxPort} {
                header_up X-Forwarded-For {http.request.header.CF-Connecting-IP}
                header_up X-Forwarded-Proto {scheme}
              }
            '';
          };
        };
        preservation.preserveAt.persist.directories = [
          {
            directory = "/var/lib/discourse";
            user = "discourse";
            group = "discourse";
            mode = "0750";
          }
          {
            directory = "/var/lib/redis-discourse";
            user = "redis-discourse";
            group = "redis-discourse";
            mode = "0700";
          }
        ];
        systemd.services.discourse = {
          after = [ "vaultix-activate.service" ];
          requires = [ "vaultix-activate.service" ];
          preStart = lib.mkAfter (
            let
              avatarEnv = lib.optionalString (cfg.defaultAvatar != null) ''
                export LIUXU_DEFAULT_AVATAR_PATH=${lib.escapeShellArg (toString cfg.defaultAvatar)}
              '';
            in
            ''
              ${avatarEnv}
              discourse-rake liuxu:setup
            ''
          );
          restartTriggers = [
            config.vaultix.secrets."discourse/secretKeyBase".file
            config.vaultix.secrets."discourse/adminPassword".file
          ]
          ++ lib.optional (cfg.defaultAvatar != null) cfg.defaultAvatar;
        };
      };
  };
}
