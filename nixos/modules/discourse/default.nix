{ config, lib, ... }:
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
          backendSettings.redis_port = cfg.redisPort;
          secretKeyBaseFile = config.vaultix.secrets."discourse/secretKeyBase".path;
          admin.passwordFile = config.vaultix.secrets."discourse/adminPassword".path;
          siteSettings.security.force_https = lib.mkForce true;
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
          restartTriggers = [
            config.vaultix.secrets."discourse/secretKeyBase".file
            config.vaultix.secrets."discourse/adminPassword".file
          ];
        };
      };
  };
}
