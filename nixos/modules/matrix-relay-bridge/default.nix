{
  config,
  lib,
  pkgs,
  ...
}:
{
  here = {
    switch = {
      generate = true;
      default = false;
      premise = [ "discourse" ];
    };

    options =
      let
        desc = lib.liuxu.mkOsDesc;
      in
      {
        package = lib.mkOption {
          type = lib.types.package;
          default = pkgs.matrix-relay-bridge;
          description = desc "matrix-relay-bridge package.";
        };

        user = lib.mkOption {
          type = lib.types.str;
          default = "matrix-relay-bridge";
          description = desc "Unix user running the relay bridge.";
        };

        group = lib.mkOption {
          type = lib.types.str;
          default = "matrix-relay-bridge";
          description = desc "Unix group running the relay bridge.";
        };

        home = lib.mkOption {
          type = lib.types.str;
          default = "/var/lib/matrix-relay-bridge";
          description = desc "Persistent state directory of the relay bridge.";
        };

        port = lib.mkOption {
          type = lib.types.port;
          default = 8091;
          description = desc "Localhost port the relay bridge listens on for Discourse events.";
        };

        matrix = {
          homeserver = lib.mkOption {
            type = lib.types.str;
            example = "https://matrix.example.org";
            description = desc "Matrix homeserver base URL.";
          };

          userId = lib.mkOption {
            type = lib.types.str;
            example = "@matrix-relay-bridge:example.org";
            description = desc "Full Matrix user ID of the relay bot.";
          };

          tokenSecret = lib.mkOption {
            type = lib.types.str;
            default = "matrix-relay-bridge/matrix-token";
            description = desc ''
              vaultix secret id holding the Matrix bot access token.
              Declare it on the device, e.g. under
              `liuxu.nixos.vaultix.localMachine.secrets`.
            '';
          };

          registrationTokenSecret = lib.mkOption {
            type = lib.types.str;
            default = "matrix-relay-bridge/matrix-registration-token";
            description = desc ''
              vaultix secret id holding the Continuwuity registration token used
              to create per-origin Matrix virtual users. Declare it on the
              device, e.g. under `liuxu.nixos.vaultix.localMachine.secrets`.
            '';
          };

          roomId = lib.mkOption {
            type = lib.types.str;
            example = "!roomid:example.org";
            description = desc "Matrix room ID bridged to Discourse and Telegram.";
          };
        };

        telegram = {
          apiBase = lib.mkOption {
            type = lib.types.str;
            default = "https://api.telegram.org";
            description = desc "Telegram Bot API base URL.";
          };

          tokenSecret = lib.mkOption {
            type = lib.types.str;
            default = "matrix-relay-bridge/telegram-token";
            description = desc ''
              vaultix secret id holding the Telegram bot token.
              Declare it on the device, e.g. under
              `liuxu.nixos.vaultix.localMachine.secrets`.
            '';
          };

          chatId = lib.mkOption {
            type = lib.types.str;
            example = "-1001234567890";
            description = desc "Telegram group chat ID bridged to the Matrix room.";
          };
        };

        discourse = {
          sharedSecret = lib.mkOption {
            type = lib.types.str;
            default = "matrix-relay-bridge/discourse-secret";
            description = desc ''
              vaultix secret id holding the shared HMAC secret used between
              Discourse and the relay bridge.
            '';
          };

          categorySlug = lib.mkOption {
            type = lib.types.singleLineStr;
            example = "general";
            description = desc "Slug of the Discourse category containing the bridged chat channel.";
          };

          channelName = lib.mkOption {
            type = lib.types.singleLineStr;
            example = "Chat";
            description = desc "Display name of the bridged Discourse chat channel.";
          };

          channelSlug = lib.mkOption {
            type = lib.types.nullOr lib.types.singleLineStr;
            default = null;
            example = "chat";
            description = desc "Slug used when creating the bridged Discourse chat channel; null lets Discourse generate one.";
          };

          autoJoinUsers = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = desc "Whether the bridged Discourse chat channel auto-joins users.";
          };

          botUsername = lib.mkOption {
            type = lib.types.singleLineStr;
            default = "matrix_bridge";
            description = desc "Discourse username used by the relay bridge for inbound messages.";
          };

          botName = lib.mkOption {
            type = lib.types.singleLineStr;
            default = "Matrix/Telegram 桥";
            description = desc "Display name of the Discourse relay bridge user.";
          };
        };
      };

    apply =
      let
        cfg = config.liuxu.nixos.matrix-relay-bridge;
        envTemplate = "matrix-relay-bridge/env";
        secretTemplate = "matrix-relay-bridge/discourse-secret";
        registrationTokenTemplate = "matrix-relay-bridge/matrix-registration-token";
        manifest = pkgs.writeText "discourse-matrix-bridge.json" (
          builtins.toJSON {
            categorySlug = cfg.discourse.categorySlug;
            channelName = cfg.discourse.channelName;
            channelSlug = cfg.discourse.channelSlug;
            autoJoinUsers = cfg.discourse.autoJoinUsers;
            botUsername = cfg.discourse.botUsername;
            botName = cfg.discourse.botName;
            serviceUrl = "http://127.0.0.1:${cfg.port}/discourse/events";
          }
        );
        bridgeConfig = pkgs.writeText "matrix-relay-bridge.json" (
          builtins.toJSON {
            matrix = {
              inherit (cfg.matrix) homeserver userId roomId;
            };
            telegram = {
              inherit (cfg.telegram) apiBase chatId;
            };
            discourse = {
              baseUrl = "http://127.0.0.1:${config.liuxu.nixos.discourse.nginxPort}";
            };
            http = {
              host = "127.0.0.1";
              port = cfg.port;
            };
            statePath = "${cfg.home}/state.json";
          }
        );
      in
      lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = builtins.hasAttr cfg.matrix.tokenSecret config.vaultix.secrets;
            message = "liuxu.nixos.matrix-relay-bridge.matrix.tokenSecret must be declared as a vaultix secret on the device.";
          }
          {
            assertion = builtins.hasAttr cfg.matrix.registrationTokenSecret config.vaultix.secrets;
            message = "liuxu.nixos.matrix-relay-bridge.matrix.registrationTokenSecret must be declared as a vaultix secret on the device.";
          }
          {
            assertion = builtins.hasAttr cfg.telegram.tokenSecret config.vaultix.secrets;
            message = "liuxu.nixos.matrix-relay-bridge.telegram.tokenSecret must be declared as a vaultix secret on the device.";
          }
          {
            assertion = builtins.hasAttr cfg.discourse.sharedSecret config.vaultix.secrets;
            message = "liuxu.nixos.matrix-relay-bridge.discourse.sharedSecret must be declared as a vaultix secret on the device.";
          }
          {
            assertion = cfg.matrix.roomId != "" && cfg.matrix.homeserver != "";
            message = "liuxu.nixos.matrix-relay-bridge.matrix.roomId and homeserver must be set.";
          }
          {
            assertion = cfg.telegram.chatId != "";
            message = "liuxu.nixos.matrix-relay-bridge.telegram.chatId must be set.";
          }
        ];

        users.groups.${cfg.group} = { };

        users.users.${cfg.user} = {
          isSystemUser = true;
          inherit (cfg) home;
          group = cfg.group;
          createHome = true;
          homeMode = "0700";
          description = "Matrix/Telegram/Discourse relay bridge";
        };

        preservation.preserveAt.persist.directories = [
          {
            directory = cfg.home;
            inherit (cfg) user group;
            mode = "0700";
            parent.mode = "0700";
          }
        ];

        vaultix.templates.${envTemplate} = {
          content = ''
            MATRIX_ACCESS_TOKEN=${config.vaultix.placeholder.${cfg.matrix.tokenSecret}}
            MATRIX_REGISTRATION_TOKEN=${config.vaultix.placeholder.${cfg.matrix.registrationTokenSecret}}
            TELEGRAM_BOT_TOKEN=${config.vaultix.placeholder.${cfg.telegram.tokenSecret}}
            BRIDGE_SHARED_SECRET=${config.vaultix.placeholder.${cfg.discourse.sharedSecret}}
          '';
          owner = "root";
          group = "root";
          mode = "0400";
        };

        vaultix.templates.${secretTemplate} = {
          content = config.vaultix.placeholder.${cfg.discourse.sharedSecret};
          owner = "discourse";
          group = "discourse";
          mode = "0400";
        };

        vaultix.templates.${registrationTokenTemplate} = {
          content = config.vaultix.placeholder.${cfg.matrix.registrationTokenSecret};
          owner = config.services.matrix-continuwuity.user;
          group = config.services.matrix-continuwuity.group;
          mode = "0400";
        };

        services.matrix-continuwuity.settings.global.registration_token_file =
          config.vaultix.templates.${registrationTokenTemplate}.path;

        systemd.services.continuwuity = {
          restartTriggers = [
            config.vaultix.secrets.${cfg.matrix.registrationTokenSecret}.file
          ];
        };

        systemd.tmpfiles.rules = [
          "d ${cfg.home} 0700 ${cfg.user} ${cfg.group} -"
        ];

        systemd.services.discourse = {
          environment = {
            LIUXU_MATRIX_BRIDGE_MANIFEST = toString manifest;
            LIUXU_MATRIX_BRIDGE_SECRET_FILE = toString config.vaultix.templates.${secretTemplate}.path;
          };
          preStart = lib.mkAfter ''
            discourse-rake matrix_bridge:setup
          '';
          restartTriggers = [
            manifest
            config.vaultix.secrets.${cfg.discourse.sharedSecret}.file
          ];
        };

        systemd.services.matrix-relay-bridge-init = {
          description = "Prepare Matrix relay bridge directories";
          before = [ "matrix-relay-bridge.service" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${pkgs.systemd}/bin/systemd-tmpfiles --create --prefix=${cfg.home}";
          };
        };

        systemd.services.matrix-relay-bridge = {
          description = "Matrix/Telegram/Discourse relay bridge";
          wantedBy = [ "multi-user.target" ];
          unitConfig.StartLimitIntervalSec = 0;
          wants = [
            "network-online.target"
            "systemd-tmpfiles-setup.service"
          ];
          after = [
            "network-online.target"
            "systemd-tmpfiles-setup.service"
            "matrix-relay-bridge-init.service"
            "vaultix-activate.service"
          ];
          requires = [
            "matrix-relay-bridge-init.service"
            "vaultix-activate.service"
          ];
          restartTriggers = [
            manifest
            config.vaultix.templates.${envTemplate}.path
          ];

          serviceConfig = {
            Type = "simple";
            User = cfg.user;
            Group = cfg.group;
            WorkingDirectory = cfg.home;
            EnvironmentFile = config.vaultix.templates.${envTemplate}.path;
            ExecStart = "${cfg.package}/bin/matrix-relay-bridge --config ${bridgeConfig}";
            Restart = "always";
            RestartSec = 5;
            UMask = "0077";

            NoNewPrivileges = true;
            PrivateTmp = true;
            ProtectSystem = "strict";
            ProtectHome = true;
            ReadWritePaths = [ cfg.home ];
            RestrictAddressFamilies = [
              "AF_UNIX"
              "AF_INET"
              "AF_INET6"
              "AF_NETLINK"
            ];
            LockPersonality = true;
            ProtectKernelTunables = true;
            ProtectKernelModules = true;
            ProtectControlGroups = true;
          };
        };
      };
  };
}
