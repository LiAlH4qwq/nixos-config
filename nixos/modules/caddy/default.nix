{
  config,
  lib,
  pkgs,
  ...
}:
{
  here = {
    switch.generate = true;
    options =
      let
        desc = lib.liuxu.mkOsDesc;
      in
      {
        port = lib.mkOption {
          type = lib.types.ints.u16;
          default = 443;
          example = 8443;
          description = desc ''
            HTTPS port served by Caddy.
          '';
        };
        virtualHosts = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                hostName = lib.mkOption {
                  type = lib.types.singleLineStr;
                  example = "example.com";
                  description = desc ''
                    Canonical hostname of the virtual host.
                  '';
                };
                serverAliases = lib.mkOption {
                  type = lib.types.listOf lib.types.singleLineStr;
                  default = [ ];
                  example = [ "www.example.com" ];
                  description = desc ''
                    Additional hostnames served by the virtual host.
                  '';
                };
                extraConfig = lib.mkOption {
                  type = lib.types.lines;
                  default = "";
                  example = ''
                    reverse_proxy 127.0.0.1:8080
                  '';
                  description = desc ''
                    Extra Caddyfile directives for the virtual host.
                  '';
                };
              };
            }
          );
          default = { };
          description = desc ''
            Virtual hosts served by Caddy.
          '';
        };
      };
    apply =
      let
        cfg = config.liuxu.nixos.caddy;
        certDir = "/persist/var/lib/lego-caddy";
        certName = "lialh4.cyou";
        certFile = "${certDir}/certificates/${certName}.crt";
        keyFile = "${certDir}/certificates/${certName}.key";
        domains = lib.unique (
          [ certName ]
          ++ lib.concatMap (vhost: [ vhost.hostName ] ++ vhost.serverAliases) (
            lib.attrValues cfg.virtualHosts
          )
        );
        domainArgs = lib.concatMapStringsSep " " (d: "--domains ${lib.escapeShellArg d}") domains;
        caddyGroup = config.services.caddy.group;
        deploy = pkgs.writeShellScript "lego-caddy-deploy" ''
          ${pkgs.coreutils}/bin/chgrp ${caddyGroup} ${keyFile}
          ${pkgs.coreutils}/bin/chmod 640 ${keyFile}
          ${pkgs.coreutils}/bin/chmod 644 ${certFile}
          ${pkgs.systemd}/bin/systemctl is-active --quiet caddy && ${pkgs.systemd}/bin/systemctl reload --no-block caddy || true
        '';
        legoService = remainAfterExit: {
          description = "Let's Encrypt certificate for ${certName}";
          after = [
            "network-online.target"
            "vaultix-activate.service"
          ];
          wants = [ "network-online.target" ];
          requires = [ "vaultix-activate.service" ];
          path = [
            pkgs.coreutils
            pkgs.systemd
          ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = remainAfterExit;
            EnvironmentFile = config.vaultix.templates."caddy/cloudflare".path;
            ExecStart = "${pkgs.lego}/bin/lego run --accept-tos --path ${certDir} --cert.name ${certName} --email lialh4qwq@outlook.com --dns cloudflare --dns.propagation.disable-ans --dns.propagation.disable-rns ${domainArgs}";
            ExecStartPost = "${deploy}";
          };
        };
      in
      {
        services.caddy = {
          enable = true;
          httpsPort = cfg.port;
          virtualHosts = builtins.mapAttrs (_: vhost: {
            inherit (vhost) hostName serverAliases;
            extraConfig = ''
              encode zstd gzip
              tls ${certFile} ${keyFile}
              ${vhost.extraConfig}
            '';
          }) cfg.virtualHosts;
        };

        systemd.services = {
          lego-cert = legoService true;
          lego-renew = legoService false;
          caddy = {
            after = [ "lego-cert.service" ];
            wants = [ "lego-cert.service" ];
          };
        };

        systemd.timers.lego-renew = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = "daily";
            Persistent = true;
            RandomizedDelaySec = "1h";
          };
        };

        systemd.tmpfiles.rules = [
          "d ${certDir} 0755 root root -"
          "d ${certDir}/certificates 0755 root root -"
        ];

        vaultix.templates."caddy/cloudflare".content = "CF_DNS_API_TOKEN=${
          config.vaultix.placeholder."cloudflare-ddns/apiToken"
        }\n";
      };
  };
}
