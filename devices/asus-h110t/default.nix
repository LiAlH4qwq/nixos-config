{
  config,
  lib,
  pkgs,
  scopes,
  ...
}:
{
  imports = [
    (lib.nix-tree-modules.mkTree {
      inherit scopes;
      scopeName = "device";
      dir = ./fs;
      base = [ "fs" ];
    })
    (lib.nix-tree-modules.mkTree {
      inherit scopes;
      scopeName = "device";
      dir = ./users;
      base = [ "users" ];
    })
  ];

  liuxu = {
    nixos = {
      ai.soulsteads-messaging = {
        enable = true;
        botName = "冰糖雪梨";
        user = "bingtangxueli";
        group = "bingtangxueli";
        matrix = {
          homeserver = "https://matrix.lialh4.cyou";
          userId = "@bingtangxueli:lialh4.cyou";
          trigger = "!冰糖雪梨";
          allowedUsers = [ "@lialh4:lialh4.cyou" ];
          allowedRooms = [ "!zJkEPdjz6LfLecr5JerZp5VCHz0SFJfCZjlCMPCmfcg" ];
          encryption = true;
        };
      };
      bluetooth.enable = true;
      builder.enable = true;
      caddy.port = 50288;
      cloudflare-cli.accountId = "6caa01a8265fdec3270bbbd01ddab993";
      cloudflare-ddns = {
        enable = true;
        credentialsFile = config.vaultix.templates."cloudflare-ddns/credentials".path;
        provider = {
          ipv4 = "none";
          ipv6 = "local.iface:enp0s31f6";
        };
        ip6Filter = "!addr-in(fd00::/64)";
        proxied = "!is(genshin.lialh4.cyou)";
        ip6Domains = [
          "genshin.lialh4.cyou{hostid6=[::10,::20]}"
          # "vaultwarden.lialh4.cyou{hostid6=[::10,::20]}"
        ];
      };
      cloudflared = {
        enable = true;
        tunnels = {
          a00f657a-254c-496a-bc41-6cb0d6ec4535 = {
            default = "http_status:404";
            # sing-box's AnyTLS carries TCP only, so QUIC cannot cross the
            # VPS relay. Keep the tunnel on HTTP/2 and keep sessions alive.
            protocol = "http2";
            credentialsFile = config.vaultix.templates."cloudflared/tunnels/LiAlH4-Server/credentials".path;
            ingress = {
              "hsr.lialh4.cyou" = "ssh://localhost:22";
              "vaultwarden.lialh4.cyou" = {
                service = "https://localhost:${config.liuxu.nixos.caddy.port}";
                originRequest.originServerName = "vaultwarden.lialh4.cyou";
              };
              "matrix.lialh4.cyou" = {
                service = "https://localhost:${config.liuxu.nixos.caddy.port}";
                originRequest.originServerName = "matrix.lialh4.cyou";
              };
              "fedi.lialh4.cyou" = {
                service = "https://localhost:${config.liuxu.nixos.caddy.port}";
                originRequest.originServerName = "fedi.lialh4.cyou";
              };
              "relight.lialh4.cyou" = {
                service = "https://localhost:${config.liuxu.nixos.caddy.port}";
                originRequest.originServerName = "relight.lialh4.cyou";
              };
            };
          };
        };
      };
      continuwuity = {
        enable = true;
        settings.global = {
          allow_registration = true;
          ip_range_denylist = [
            "127.0.0.0/8"
            "10.0.0.0/8"
            "172.16.0.0/12"
            "192.168.0.0/16"
            "100.64.0.0/10"
            "192.0.0.0/24"
            "169.254.0.0/16"
            "192.88.99.0/24"
            "192.0.2.0/24"
            "198.51.100.0/24"
            "203.0.113.0/24"
            "224.0.0.0/4"
            "::1/128"
            "fe80::/10"
            "2001:db8::/32"
            "ff00::/8"
            "fec0::/10"
          ];
          server_name = "lialh4.cyou";
          well_known.client = "https://matrix.lialh4.cyou";
          trusted_servers = [
            "mat.stelpolva.moe"
            "catgirl.cloud"
            "unredacted.org"
            "matrix.org"
          ];
        };
      };
      discourse = {
        defaultAvatar = ../../assets/Transparent_Akkarin_Transparentized.png;
        emoji = {
          enable = true;
          groups = {
            hutao = {
              label = "貓貓胡桃";
              source = ../../assets/emoji/hutao;
            };
            miku16 = {
              label = "初音未来16周年";
              source = ../../assets/emoji/miku16;
            };
            miku2020 = {
              label = "初音未来2020";
              source = ../../assets/emoji/miku2020;
            };
            miku2021 = {
              label = "初音未来2021";
              source = ../../assets/emoji/miku2021;
            };
            miku2022 = {
              label = "初音未来2022";
              source = ../../assets/emoji/miku2022;
            };
            miku2024 = {
              label = "初音未来2024";
              source = ../../assets/emoji/miku2024;
            };
            prts = {
              label = "普瑞赛斯";
              source = ../../assets/emoji/prts;
            };
            tuanzi = {
              label = "喵喵团子";
              source = ../../assets/emoji/tuanzi;
            };
            yannan = {
              label = "厌男";
              source = ../../assets/emoji/yannan;
            };
            yuexinmiao = {
              label = "月薪喵与喵喵";
              source = ../../assets/emoji/yuexinmiao;
            };
          };
        };
        enable = true;
        service = {
          hostname = "relight.lialh4.cyou";
          admin = {
            username = "lialh4";
            email = "lialh4qwq@outlook.com";
            fullName = "LiAlH4";
          };
          mail.contactEmailAddress = "lialh4qwq@outlook.com";
          # Discourse refuses to load default_locale as a regular site setting, so
          # pin it through discourse.conf (GlobalSetting) instead.
          backendSettings.default_locale = "zh_CN";
          siteSettings = {
            basic.enable_user_tips = true;
            branding = {
              logo = "";
              logo_small = "";
            };
            chat.chat_channel_retention_days = 0;
            discourse_reactions.discourse_reactions_allow_any_emoji = true;
            email = {
              disable_digest_emails = true;
              disable_emails = "no";
            };
            files = {
              authorized_extensions = "jpg|jpeg|png|gif|heic|heif|webp|avif|svg|jxl|mov|mp4|webm|m4v|3gp|ogv|avi|mpeg|mp3|ogg|m4a|wav|aac|flac|txt|pdf|doc|docx|csv";
              automatically_download_gravatars = false;
              max_attachment_size_kb = 131072;
            };
            login = {
              allow_passkeys_for_2fa = true;
              enable_discourse_id = true;
              enable_local_logins = true;
              # Disable passwordless one-click email login.
              enable_local_logins_via_email = false;
              must_approve_users = true;
            };
            navigation.default_navigation_menu_categories = "4|5|2|3";
            posting = {
              body_min_entropy = 1;
              emoji_set = "twemoji";
              min_first_post_length = 1;
              min_personal_message_post_length = 1;
              min_personal_message_title_length = 1;
              min_post_length = 1;
              min_topic_title_length = 1;
              title_min_entropy = 1;
            };
            required = {
              short_site_description = "Project Relight TransF 社区";
              site_description = "Project ReLight 是一个女性倾向跨性别者社区";
              title = "Project ReLight";
            };
            security = {
              enforce_second_factor_on_external_auth = false;
            };
            uncategorized = {
              default_composer_category = "4";
              enable_site_owner_onboarding = false;
            };
            user_preferences = {
              default_categories_muted = "6";
              default_email_digest_frequency = 0;
              default_email_level = 2;
              default_email_messages_level = 2;
              disable_mailing_list_mode = true;
            };
            users = {
              enable_user_status = true;
              full_name_requirement = "optional_at_signup";
              max_username_length = 60;
              min_username_length = 1;
              unicode_usernames = true;
            };
          };
        };
        categories = {
          general = {
            name = "公开区";
            slug = "public";
            color = "25AAE2";
            textColor = "FFFFFF";
            styleType = "emoji";
            emoji = "blue_book";
            description = "这里是公开区，是所有人都能看到的分区，包括<strong>未注册用户</strong>，即<strong>游客</strong>，甚至是搜索引擎或者<strong>其它网络爬虫</strong>，所以请注意隐私，避免泄漏。";
            position = 3;
            customFields.has_chat_enabled = true;
          };
          recycle-bin = {
            name = "回收站";
            slug = "recycle";
            parent = "staff";
            color = "0088CC";
            textColor = "FFFFFF";
            styleType = "emoji";
            icon = "square-full";
            emoji = "recycling_symbol";
            description = "这里是回收站，站务版的子分区，和站务版一样，仅版主和管理员可见，一些不宜公开、有争议、有必要留以审计的帖子可被移动至此。";
            position = 5;
            permissions = {
              "管理人员" = "full";
            };
            muteForAllUsers = true;
          };
          site-feedback = {
            name = "站点反馈";
            slug = "feedback";
            color = "808281";
            textColor = "FFFFFF";
            styleType = "emoji";
            emoji = "open_mailbox_with_raised_flag";
            description = "这是站点反馈与公告板块，您可在此反馈、讨论站点问题，我们也会在此发布站点相关公告。";
            position = 1;
          };
          staff = {
            name = "站务版";
            slug = "staff";
            color = "E45735";
            textColor = "FFFFFF";
            styleType = "emoji";
            emoji = "shield";
            description = "这里是仅版主和管理员可见的站务版，可在此讨论不便公开的站务管理问题。";
            position = 2;
            permissions = {
              "管理人员" = "full";
            };
            customFields.has_chat_enabled = true;
          };
          tutorial = {
            name = "站点知识";
            slug = "tutorial";
            parent = "site-feedback";
            color = "808281";
            textColor = "FFFFFF";
            styleType = "emoji";
            emoji = "blue_book";
            description = "这里是站点知识，收录论坛使用指南、常见问题与教程。";
            position = 6;
          };
          users = {
            name = "用户区";
            slug = "userland";
            color = "0088CC";
            textColor = "FFFFFF";
            styleType = "emoji";
            icon = "square-full";
            emoji = "hugs";
            description = "这里是用户区，是只有已注册的用户才能访问的分区，有一定的隐私性和安全性，可防止内容被恶意网络爬虫等工具访问。";
            position = 4;
            permissions = {
              trust_level_0 = "full";
            };
          };
        };
        smtp = {
          serverAddress = "smtp.resend.com";
          # The anytls VPS blocks outbound 587 and 465, so use Resend's
          # equivalent STARTTLS port on 2587.
          port = 2587;
          username = "resend";
          passwordFile = config.vaultix.secrets."discourse/smtpPassword".path;
          fromAddress = "noreply@relight.lialh4.cyou";
        };
        userFields.pronouns = {
          name = "人称";
          description = "您希望别人以何种人称称呼您？";
          position = 1;
        };
      };
      kernel.package = pkgs.cachyosKernels.linuxPackages-cachyos-latest-lto-x86_64-v3;
      matrix-relay-bridge = {
        enable = true;
        matrix = {
          homeserver = "https://matrix.lialh4.cyou";
          userId = "@matrix-relay-bridge:lialh4.cyou";
          roomId = "!rqA9BgleXQdP28RoiHegDm2VC_N3qhEcXfyDBmHaxDU";
        };
        telegram.chatId = "-1006098130097";
        discourse = {
          categorySlug = "userland";
          channelName = "用户区聊天群";
          channelSlug = "userland-chat";
        };
      };
      misskey = {
        enable = true;
        service = {
          database.createLocally = true;
          redis.createLocally = true;
          meilisearch.createLocally = true;
          meilisearch.keyFile = config.vaultix.secrets."meilisearch/masterKey".path;
          settings = {
            url = "https://fedi.lialh4.cyou/";
            mediaProxy = "https://misskey-media-proxy.lialh4.cyou";
            allowedPrivateNetworks = [ "198.18.0.0/15" ];
            fulltextSearch.provider = "meilisearch";
            meilisearch.index = "fedi_lialh4_cyou";
            setupPassword = "@SETUP_PASSWORD@";
          };
        };
      };
      network = {
        firewalld = {
          services = {
            ssh-lialh4.ports = [
              {
                port = 14159;
                protocol = "tcp";
              }
            ];
            samba-lialh4.ports = [
              {
                port = 26535;
                protocol = "tcp";
              }
            ];
            qbittorrent-lialh4.ports =
              map
                (x: {
                  port = 23846;
                  protocol = x;
                })
                [
                  "tcp"
                  "udp"
                ];
            caddy-lialh4.ports =
              map
                (x: {
                  port = 50288;
                  protocol = x;
                })
                [
                  "tcp"
                  "udp"
                ];
          };
          zones = {
            public.services = [
              "ssh-lialh4"
              "samba-lialh4"
              "qbittorrent-lialh4"
              "caddy-lialh4"
            ];
            trusted.sources = [
              { address = "fd00::/64"; }
              { address = "192.168.1.0/24"; }
            ];
          };
        };
        song-of-welkin-moon.enable = true;
      };
      podman.enable = true;
      qbittorrent.enable = true;
      samba = {
        enable = true;
        port.tcp.alts = [ 26535 ];
        passwordFile.lialh4 = config.vaultix.secrets."samba/users/lialh4/password".path;
        share.data = {
          path = "/mnt/data/lialh4";
          readOnly = false;
          user = "lialh4";
          group = "users";
        };
      };
      secureboot.enable = true;
      ssh.ports = [
        22
        14159
      ];
      vaultix = {
        hostPubkey = ./vaultix-host.pub;
        localMachine = {
          beforeUserborn = [ "users/lialh4/hashedPassword" ];
          secrets = {
            "cloudflare-ddns/apiToken" = { };
            "cloudflared/accountTag" = { };
            "cloudflared/tunnels/LiAlH4-Server/tunnelId" = { };
            "cloudflared/tunnels/LiAlH4-Server/tunnelSecret" = { };
            "cloudflared/tunnels/LiAlH4-Server/endpoint" = { };
            "discourse/adminPassword" = {
              owner = "discourse";
              group = "discourse";
              mode = "0400";
            };
            "discourse/secretKeyBase" = {
              owner = "discourse";
              group = "discourse";
              mode = "0400";
            };
            "discourse/smtpPassword" = {
              owner = "discourse";
              group = "discourse";
              mode = "0400";
            };
            "matrix-relay-bridge/discourse-secret" = { };
            "matrix-relay-bridge/matrix-registration-token" = { };
            "matrix-relay-bridge/matrix-token" = { };
            "matrix-relay-bridge/telegram-token" = { };
            "samba/users/lialh4/password" = { };
            "soulsteads-messaging/matrix-token" = { };
            "users/lialh4/hashedPassword" = { };
            "pin/users/lialh4/hashedPassword" = { };
            "misskey/setupPassword" = {
              owner = "misskey";
              group = "misskey";
              mode = "0400";
            };
            "meilisearch/masterKey" = {
              owner = "misskey";
              group = "misskey";
              mode = "0400";
            };
          };
          templates =
            let
              ph = config.vaultix.placeholder;
            in
            {
              "cloudflare-ddns/credentials" = {
                content = "CLOUDFLARE_API_TOKEN=${ph."cloudflare-ddns/apiToken"}";
                owner = config.users.users.cloudflare-ddns.name;
                group = config.users.users.cloudflare-ddns.group;
              };
              "cloudflared/tunnels/LiAlH4-Server/credentials".content = builtins.toJSON {
                AccountTag = ph."cloudflared/accountTag";
                TunnelID = ph."cloudflared/tunnels/LiAlH4-Server/tunnelId";
                TunnelSecret = ph."cloudflared/tunnels/LiAlH4-Server/tunnelSecret";
                Endpoint = ph."cloudflared/tunnels/LiAlH4-Server/endpoint";
              };
            };
        };
      };
      vaultwarden.enable = true;
    };
    system.version-when-installed = "25.11";
  };

  services.meilisearch = {
    masterKeyFile = config.vaultix.secrets."meilisearch/masterKey".path;
    settings.env = "production";
  };

  systemd.services.misskey.serviceConfig.ExecStartPre = lib.mkAfter [
    (pkgs.writeShellScript "misskey-setup-password" ''
      for f in /run/misskey/default.yml /run/misskey/default.json; do
        [ -f "$f" ] || continue
        ${lib.getExe pkgs.replace-secret} '@SETUP_PASSWORD@' ${
          lib.escapeShellArg config.vaultix.secrets."misskey/setupPassword".path
        } "$f"
      done
    '')
  ];
}
