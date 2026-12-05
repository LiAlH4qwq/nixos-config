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
        enable = true;
        service = {
          hostname = "relight.lialh4.cyou";
          admin = {
            username = "lialh4";
            email = "lialh4qwq@outlook.com";
            fullName = "LiAlH4";
          };
          mail.contactEmailAddress = "lialh4qwq@outlook.com";
          siteSettings = {
            email = {
              disable_digest_emails = true;
              disable_emails = "no";
              email_time_window_mins = 2000000000;
              personal_email_time_window_seconds = 2000000000;
            };
            login.must_approve_users = true;
            required = {
              title = "Project ReLight";
              site_description = "Project ReLight 社区论坛";
            };
            user_preferences = {
              default_email_digest_frequency = 0;
              default_email_level = 2;
              default_email_messages_level = 2;
            };
          };
        };
        smtp = {
          serverAddress = "smtp.resend.com";
          port = 587;
          username = "resend";
          passwordFile = config.vaultix.secrets."discourse/smtpPassword".path;
          fromAddress = "noreply@relight.lialh4.cyou";
        };
      };
      kernel.package = pkgs.cachyosKernels.linuxPackages-cachyos-latest-lto-x86_64-v3;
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
        hostPubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEHgPw52HnxnsDNsnUxOLdMxfMiRdF7T0zbqO6dlBFgZ";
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
