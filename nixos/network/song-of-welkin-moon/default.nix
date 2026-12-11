{
  config,
  inputs,
  lib,
  ...
}:
{
  imports = [ inputs.hoyofall.nixosModules.default ];

  here = {
    switch = {
      generate = true;
      premise = [ "network" ];
    };
    apply = {
      vaultix.secrets."mihoyo/providerUrls/alink" = { };
      vaultix.secrets."anytls/password" = { };
      vaultix.templates."hoyofall/default".content = "DEFAULT_URL=${
        config.vaultix.placeholder."mihoyo/providerUrls/alink"
      }";
      services = {
        hoyofall = {
          enable = true;
          singboxIntegration.enable = true;
          settings = {
            subscriptions.default = {
              intervalSeconds = 6 * 60 * 60;
              userAgent = "clash.meta/v1.19.0";
              urlEnv = "DEFAULT_URL";
            };
            groups.custom =
              let
                regMap = {
                  hk = "🇭🇰";
                  tw = "🇹🇼";
                  sg = "🇸🇬";
                  uk = "🇬🇧";
                  us = "🇺🇸";
                  ca = "🇨🇦";
                };
              in
              (
                regMap
                |> lib.mapAttrs' (
                  n: v: {
                    name = "${n}-auto";
                    value = {
                      level = 1;
                      type = "urltest";
                      includeRegexes = [ "^${v}" ];
                    };
                  }
                )
              )
              // (
                {
                  default = "hk-auto";
                  ai-not-cn = "tw-auto";
                  github = "hk-auto";
                }
                |> builtins.mapAttrs (
                  _: v: {
                    level = 2;
                    type = "selector";
                    default = v;
                    includeLevels = [ 1 ];
                    includeProxies = true;
                    includeDirect = true;
                  }
                )
              );
          };
          environmentFile = config.vaultix.templates."hoyofall/default".path;
        };
        sing-box.enable = true;
      };
      systemd.services = lib.mkMerge [
        (
          let
            after = [ "vaultix-activate.service" ];
          in
          {
            sing-box = {
              inherit after;
              requires = after;
            };
            hoyofall = {
              inherit after;
              requires = after;
            };
          }
        )
        (lib.mapAttrs' (
          id: _:
          lib.nameValuePair "cloudflared-tunnel-${id}" {
            partOf = [ "sing-box.service" ];
            after = [ "sing-box.service" ];
          }
        ) config.liuxu.nixos.cloudflared.tunnels)
        {
          # Keep sing-box bootable when the subscription is unreachable and
          # no hoyofall fragment was produced.
          hoyofall-inject-singbox.postStart = lib.mkAfter (
            let
              fallback = builtins.toJSON {
                outbounds = [
                  {
                    type = "direct";
                    tag = "default";
                  }
                  {
                    type = "direct";
                    tag = "ai-not-cn";
                  }
                  {
                    type = "direct";
                    tag = "github";
                  }
                ];
              };
            in
            ''
              if ! [ -e /run/sing-box/zz-hoyofall.json ]; then
                printf '%s\n' ${lib.escapeShellArg fallback} > /run/sing-box/zz-hoyofall.json
                chmod 644 /run/sing-box/zz-hoyofall.json
              fi
            ''
          );
        }
      ];
    };
  };
}
