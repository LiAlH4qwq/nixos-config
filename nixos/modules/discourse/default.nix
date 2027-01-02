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
        categories = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                name = lib.mkOption {
                  type = lib.types.singleLineStr;
                  description = desc "Display name of the category.";
                };
                slug = lib.mkOption {
                  type = lib.types.nullOr lib.types.singleLineStr;
                  default = null;
                  description = desc ''
                    URL slug of the category.  `null` uses the attribute key;
                    an empty string leaves the category without an explicit
                    slug, matching it by name instead.
                  '';
                };
                parent = lib.mkOption {
                  type = lib.types.nullOr lib.types.singleLineStr;
                  default = null;
                  description = desc ''
                    Key of the parent category, for example `staff`.
                    `null` keeps the category at the top level.
                  '';
                };
                color = lib.mkOption {
                  type = lib.types.strMatching "[0-9A-Fa-f]{6}";
                  default = "0088CC";
                  description = desc "Background color of the category, as six hex digits.";
                };
                textColor = lib.mkOption {
                  type = lib.types.strMatching "[0-9A-Fa-f]{6}";
                  default = "FFFFFF";
                  description = desc "Text color of the category, as six hex digits.";
                };
                styleType = lib.mkOption {
                  type = lib.types.enum [
                    "square"
                    "icon"
                    "emoji"
                  ];
                  default = "square";
                  description = desc "How the category badge is drawn.";
                };
                icon = lib.mkOption {
                  type = lib.types.nullOr lib.types.singleLineStr;
                  default = null;
                  description = desc "Font Awesome icon used when `styleType = \"icon\"`.";
                };
                emoji = lib.mkOption {
                  type = lib.types.nullOr lib.types.singleLineStr;
                  default = null;
                  description = desc "Emoji used when `styleType = \"emoji\"`.";
                };
                description = lib.mkOption {
                  type = lib.types.lines;
                  default = "";
                  description = desc "Category description, rendered as Markdown/HTML.";
                };
                position = lib.mkOption {
                  type = lib.types.nullOr lib.types.int;
                  default = null;
                  description = desc ''
                    Position of the category in the category list.
                    `null` leaves the existing position untouched.
                  '';
                };
                permissions = lib.mkOption {
                  type = lib.types.attrsOf (
                    lib.types.enum [
                      "full"
                      "create_post"
                      "readonly"
                    ]
                  );
                  default = {
                    everyone = "full";
                  };
                  description = desc ''
                    Group name to permission mapping for the category.
                    `everyone = "full"` makes the category public.
                  '';
                };
                customFields = lib.mkOption {
                  type = lib.types.attrsOf (
                    lib.types.oneOf [
                      lib.types.bool
                      lib.types.int
                      lib.types.str
                    ]
                  );
                  default = { };
                  description = desc ''
                    Category custom fields, for example
                    `has_chat_enabled = true` to create a chat channel for the
                    category.
                  '';
                };
                muteForAllUsers = lib.mkOption {
                  type = lib.types.bool;
                  default = false;
                  description = desc ''
                    Set this category to "muted" for every existing user.
                    New users can be covered with
                    `siteSettings.user_preferences.default_categories_muted`.
                  '';
                };
              };
            }
          );
          default = { };
          description = desc ''
            Categories keyed by a stable identifier.  The attribute key is
            used as the slug unless `slug` overrides it.  They are created or
            reconciled at start-up; categories that are not declared here are
            left alone.
          '';
        };
        userFields = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                name = lib.mkOption {
                  type = lib.types.singleLineStr;
                  description = desc "Name shown for the custom user field.";
                };
                description = lib.mkOption {
                  type = lib.types.str;
                  description = desc "Help text shown below the custom user field.";
                };
                type = lib.mkOption {
                  type = lib.types.enum [
                    "text"
                    "textarea"
                    "dropdown"
                    "multiselect"
                    "date"
                    "confirm"
                  ];
                  default = "text";
                  description = desc "Input type of the custom user field.";
                };
                options = lib.mkOption {
                  type = lib.types.listOf lib.types.singleLineStr;
                  default = [ ];
                  description = desc "Choices for a dropdown or multiselect field.";
                };
                requirement = lib.mkOption {
                  type = lib.types.enum [
                    "optional"
                    "for_all_users"
                    "on_signup"
                  ];
                  default = "optional";
                  description = desc "When users are required to fill in this field.";
                };
                editable = lib.mkOption {
                  type = lib.types.bool;
                  default = true;
                  description = desc "Whether users may edit the field themselves.";
                };
                showOnProfile = lib.mkOption {
                  type = lib.types.bool;
                  default = true;
                  description = desc "Whether the field is shown on user profiles.";
                };
                showOnUserCard = lib.mkOption {
                  type = lib.types.bool;
                  default = true;
                  description = desc "Whether the field is shown on user cards.";
                };
                showOnSignup = lib.mkOption {
                  type = lib.types.bool;
                  default = true;
                  description = desc "Whether the field is shown during sign-up.";
                };
                searchable = lib.mkOption {
                  type = lib.types.bool;
                  default = false;
                  description = desc "Whether the field is searchable in the user directory.";
                };
                position = lib.mkOption {
                  type = lib.types.nullOr lib.types.int;
                  default = null;
                  description = desc ''
                    Position of the field in the profile form.
                    `null` leaves the existing position untouched.
                  '';
                };
              };
            }
          );
          default = { };
          description = desc ''
            Custom user fields keyed by an internal identifier.  They are
            created or reconciled at start-up and matched by their display
            name, so the existing field with the same name is updated rather
            than duplicated.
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

        categoryManifest = pkgs.writeText "discourse-liuxu-categories.json" (
          builtins.toJSON {
            categories = lib.mapAttrsToList (key: category: {
              inherit key;
              inherit (category)
                name
                parent
                color
                textColor
                styleType
                icon
                emoji
                description
                position
                permissions
                customFields
                muteForAllUsers
                ;
              slug = if category.slug == null then key else category.slug;
            }) cfg.categories;
          }
        );
        userFieldManifest = pkgs.writeText "discourse-liuxu-user-fields.json" (
          builtins.toJSON {
            fields = lib.mapAttrsToList (key: field: {
              inherit key;
              inherit (field)
                name
                description
                type
                options
                requirement
                editable
                showOnProfile
                showOnUserCard
                showOnSignup
                searchable
                position
                ;
            }) cfg.userFields;
          }
        );
      in
      {
        assertions = [
          {
            assertion = lib.all (category: category.styleType != "emoji" || category.emoji != null) (
              lib.attrValues cfg.categories
            );
            message = "liuxu.nixos.discourse.categories: emoji style requires an `emoji`.";
          }
          {
            assertion = lib.all (category: category.styleType != "icon" || category.icon != null) (
              lib.attrValues cfg.categories
            );
            message = "liuxu.nixos.discourse.categories: icon style requires an `icon`.";
          }
          {
            assertion = lib.all (
              field:
              !(builtins.elem field.type [
                "dropdown"
                "multiselect"
              ])
              || field.options != [ ]
            ) (lib.attrValues cfg.userFields);
            message = "liuxu.nixos.discourse.userFields: dropdown and multiselect fields require `options`.";
          }
        ];
        services.discourse = {
          enable = true;
          nginx.enable = true;
          enableACME = false;
          sslCertificate = null;
          sslCertificateKey = null;
          database.ignorePostgresqlVersion = true;
          plugins = [
            pkgs.discourse-liuxu
          ]
          ++ lib.optional config.liuxu.nixos.matrix-relay-bridge.enable pkgs.discourse-matrix-bridge;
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
          extraConfig = ''
            client_max_body_size 50m;
          '';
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
          environment =
            lib.optionalAttrs (cfg.categories != { }) {
              LIUXU_CATEGORIES_MANIFEST = toString categoryManifest;
            }
            // lib.optionalAttrs (cfg.userFields != { }) {
              LIUXU_USER_FIELDS_MANIFEST = toString userFieldManifest;
            }
            // {
              LIUXU_SITE_SETTINGS_MANIFEST = "/run/discourse/config/nixos_site_settings.json";
            };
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
          ++ lib.optional (cfg.defaultAvatar != null) cfg.defaultAvatar
          ++ lib.optional (cfg.categories != { }) categoryManifest
          ++ lib.optional (cfg.userFields != { }) userFieldManifest;
        };
      };
  };
}
