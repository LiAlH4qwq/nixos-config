{
  config,
  inputs,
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
        "continuwuity"
      ]
      [
        "services"
        "matrix-continuwuity"
      ]
    )
  ];

  here = { };

  config =
    let
      cfg = config.liuxu.nixos.continuwuity;
      serverName = cfg.settings.global.server_name;
      matrixHost = "matrix.${serverName}";
      livekitHost = "livekit.${serverName}";
      turnHost = "turn.${serverName}";
      matrixPort = builtins.head cfg.settings.global.port;

      livekitPort = 7880;
      livekitRtcTcpPort = 7881;
      livekitRtcMinPort = 50100;
      livekitRtcMaxPort = 50200;
      livekitJwtPort = 8081;
      coturnMinPort = livekitRtcMaxPort + 1;
      coturnMaxPort = 65535;

      certDir = "/persist/var/lib/lego-caddy";
      certFile = "${certDir}/certificates/${serverName}.crt";
      keyFile = "${certDir}/certificates/${serverName}.key";
      coturnTlsDir = "/run/continuwuity-calls-coturn";

      livekitKeyFile = "${config.vaultix.templates."continuwuity/livekit-key".path}";
      turnSecretContinuwuity = "${config.vaultix.templates."continuwuity/turn-secret-continuwuity".path}";
      turnSecretCoturn = "${config.vaultix.templates."continuwuity/turn-secret-coturn".path}";
      turnSecretLiveKit = config.vaultix.secrets."continuwuity/turnSecret".path;

      stageCoturnTls = pkgs.writeShellScript "continuwuity-calls-coturn-tls" ''
        set -eu
        ${lib.getExe' pkgs.coreutils "install"} -d -o turnserver -g turnserver -m 0700 ${coturnTlsDir}
        ${lib.getExe' pkgs.coreutils "install"} -o turnserver -g turnserver -m 0400 ${certFile} ${coturnTlsDir}/cert.pem
        ${lib.getExe' pkgs.coreutils "install"} -o turnserver -g turnserver -m 0400 ${keyFile} ${coturnTlsDir}/key.pem
      '';

      sable = inputs.sable.packages.${pkgs.stdenv.hostPlatform.system}.sable.override {
        conf = {
          defaultHomeserver = 0;
          homeserverList = [ matrixHost ];
          allowCustomHomeservers = true;
        };
      };
    in
    lib.mkIf cfg.enable {
      services.matrix-continuwuity.package = lib.mkDefault pkgs.matrix-continuwuity;
      services.matrix-continuwuity.extraEnvironment = {
        CONTINUWUITY_MATRIX_RTC__FOCI = "[{ type = \"livekit\", livekit_service_url = \"https://${livekitHost}\" }]";
        CONTINUWUITY_TURN_SECRET_FILE = turnSecretContinuwuity;
        CONTINUWUITY_TURN_TTL = "10800";
        CONTINUWUITY_TURN_URIS = builtins.toJSON [
          "turns:${turnHost}:443?transport=tcp"
        ];
      };

      liuxu.nixos.caddy = {
        enable = true;
        virtualHosts = {
          continuwuity = {
            hostName = matrixHost;
            extraConfig = ''
              @matrix path /_matrix/* /_continuwuity/* /.well-known/matrix/*
              handle @matrix {
                reverse_proxy 127.0.0.1:${matrixPort} {
                  header_up X-Forwarded-For {http.request.header.CF-Connecting-IP}
                  header_up X-Forwarded-Proto {scheme}
                }
              }
              handle {
                root * ${sable}
                try_files {path} /index.html
                file_server
              }
            '';
          };
          livekit = {
            hostName = livekitHost;
            extraConfig = ''
              @lk-jwt-service path /sfu/get* /healthz* /get_token*
              route @lk-jwt-service {
                reverse_proxy 127.0.0.1:${livekitJwtPort}
              }
              reverse_proxy 127.0.0.1:${livekitPort}
            '';
          };
          # Only present so lego includes the TURN hostname in the certificate.
          turn = {
            hostName = turnHost;
            extraConfig = "respond 404";
          };
        };
      };

      services.caddy = {
        # caddy-l4 multiplexes TURN-over-TLS by SNI on the same listener that
        # cloudflared uses for HTTP. The origin is reached through the tunnel,
        # never through the publicly blocked IPv6 address.
        package = pkgs.caddy.withPlugins {
          plugins = [ "github.com/mholt/caddy-l4@v0.1.3" ];
          hash = "sha256-twZqaTXvLUkywYEut5nYvFM3zoXa8AotXltz+gUZV30=";
        };
        globalConfig = ''
          servers {
            listener_wrappers {
              layer4 {
                @turn tls sni ${turnHost}
                route @turn {
                  proxy 127.0.0.1:5349
                }
              }
              tls
            }
          }
        '';
      };

      services.coturn = {
        enable = true;
        realm = turnHost;
        use-auth-secret = true;
        static-auth-secret-file = turnSecretCoturn;
        listening-port = 3478;
        tls-listening-port = 5349;
        listening-ips = [ "127.0.0.1" ];
        relay-ips = [ "127.0.0.1" ];
        min-port = coturnMinPort;
        max-port = coturnMaxPort;
        no-cli = true;
        cert = "${coturnTlsDir}/cert.pem";
        pkey = "${coturnTlsDir}/key.pem";
      };

      services.livekit = {
        enable = true;
        keyFile = livekitKeyFile;
        settings = {
          port = livekitPort;
          bind_addresses = [
            ""
          ];
          rtc = {
            tcp_port = livekitRtcTcpPort;
            port_range_start = livekitRtcMinPort;
            port_range_end = livekitRtcMaxPort;
            # The public IPv6 address is blocked, so clients reach the SFU
            # through coturn/TLS. Advertise only the loopback candidate; coturn
            # runs on the same host and relays media to it.
            use_external_ip = false;
            enable_loopback_candidate = true;
            ips.includes = [ "127.0.0.1/32" ];
            turn_servers = [
              {
                host = turnHost;
                port = 443;
                protocol = "tls";
                secret_file = "/run/credentials/livekit.service/turn-secret";
              }
            ];
          };
          room.auto_create = false;
        };
      };

      services.lk-jwt-service = {
        enable = true;
        livekitUrl = "wss://${livekitHost}";
        keyFile = livekitKeyFile;
        port = livekitJwtPort;
      };

      systemd.services = {
        continuwuity = {
          after = [ "vaultix-activate.service" ];
          requires = [ "vaultix-activate.service" ];
          restartTriggers = [
            config.vaultix.secrets."continuwuity/turnSecret".file
          ];
        };

        livekit = {
          after = [ "vaultix-activate.service" ];
          requires = [ "vaultix-activate.service" ];
          serviceConfig.LoadCredential = [
            "turn-secret:${turnSecretLiveKit}"
          ];
          restartTriggers = [
            config.vaultix.secrets."continuwuity/livekitKey".file
            config.vaultix.secrets."continuwuity/turnSecret".file
          ];
        };

        lk-jwt-service = {
          after = [ "vaultix-activate.service" ];
          requires = [ "vaultix-activate.service" ];
          environment.LIVEKIT_FULL_ACCESS_HOMESERVERS = serverName;
          restartTriggers = [
            config.vaultix.secrets."continuwuity/livekitKey".file
          ];
        };

        coturn = {
          after = [
            "continuwuity-calls-coturn-tls.service"
            "vaultix-activate.service"
          ];
          requires = [
            "continuwuity-calls-coturn-tls.service"
            "vaultix-activate.service"
          ];
          restartTriggers = [
            config.vaultix.secrets."continuwuity/turnSecret".file
          ];
        };

        continuwuity-calls-coturn-tls = {
          description = "Stage the Caddy TLS certificate for coturn";
          after = [ "lego-cert.service" ];
          wants = [ "lego-cert.service" ];
          before = [ "coturn.service" ];
          wantedBy = [ "multi-user.target" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${stageCoturnTls}";
          };
        };
      };

      vaultix = {
        secrets = {
          "continuwuity/livekitKey" = { };
          "continuwuity/turnSecret" = { };
        };
        templates = {
          "continuwuity/livekit-key" = {
            owner = "root";
            group = "root";
            mode = "0400";
            content = "${config.vaultix.placeholder."continuwuity/livekitKey"}\n";
          };
          "continuwuity/turn-secret-coturn" = {
            owner = "turnserver";
            group = "turnserver";
            mode = "0400";
            content = config.vaultix.placeholder."continuwuity/turnSecret";
          };
          "continuwuity/turn-secret-continuwuity" = {
            owner = config.services.matrix-continuwuity.user;
            group = config.services.matrix-continuwuity.group;
            mode = "0400";
            content = config.vaultix.placeholder."continuwuity/turnSecret";
          };
        };
      };

      preservation.preserveAt.persist.directories = [
        {
          directory = "/var/lib/private/continuwuity";
          inherit (cfg) user group;
          mode = "0700";
          parent.mode = "0700";
        }
      ];
    };
}
