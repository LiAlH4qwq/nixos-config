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
      rtcShimPort = 8090;

      turnSecretContinuwuity = "${config.vaultix.templates."continuwuity/turn-secret-continuwuity".path}";

      # Continuwuity 26.11.1 does not implement MSC4140 delayed events, which
      # current MatrixRTC clients require to join calls. Build main instead.
      continuwuityPackage = pkgs.matrix-continuwuity.overrideAttrs (old: {
        version = "26.11.1-unstable-20261218";
        src = pkgs.fetchgit {
          url = "https://forgejo.ellis.link/continuwuation/continuwuity.git";
          rev = "47256752cfe15e4a3465bd956f2f280b6a61837e";
          hash = "sha256-khj5QEqAYdlpucz5x9TOZ9wplGSpD5QjcVs6IKWUDxk=";
        };
        cargoHash = "sha256-hr5QY4Z1c+0J3mgTKiSZCQkgeZNWKelA+JN+J31zDl4=";
        buildInputs = old.buildInputs ++ [ pkgs.aws-lc ];
      });

      # MSC4195 token endpoint shim. Continuwuity main only advertises the
      # legacy LiveKit focus; new clients ask their homeserver for the token.
      rtcTokenShim = pkgs.writeScript "rtc-token-shim" ''
        #!${pkgs.python3}/bin/python3
        import json
        import urllib.error
        import urllib.parse
        import urllib.request
        from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

        HOMESERVER = "http://127.0.0.1:${toString matrixPort}"
        JWT_SERVICE = "https://${livekitHost}"
        PATHS = {
            "/_matrix/client/v1/rtc/livekit/get_token",
            "/_matrix/client/unstable/io.element.msc4195/rtc/livekit/get_token",
            "/_matrix/client/unstable/org.matrix.msc4195/rtc/livekit/get_token",
        }

        def call(method, url, token=None, body=None):
            data = None
            # Cloudflare rejects urllib's default User-Agent with error 1010.
            headers = {
                "User-Agent": "rtc-token-shim/1.0",
                "Accept": "application/json",
            }
            if body is not None:
                data = json.dumps(body).encode()
                headers["Content-Type"] = "application/json"
            if token:
                headers["Authorization"] = "Bearer " + token
            req = urllib.request.Request(url, data=data, headers=headers, method=method)
            try:
                with urllib.request.urlopen(req, timeout=15) as resp:
                    raw = resp.read()
                    return resp.status, json.loads(raw or b"{}")
            except urllib.error.HTTPError as exc:
                raw = exc.read()
                try:
                    obj = json.loads(raw or b"{}")
                except Exception:
                    obj = {"error": raw.decode(errors="replace")}
                return exc.code, obj

        class Handler(BaseHTTPRequestHandler):
            protocol_version = "HTTP/1.1"

            def log_message(self, fmt, *args):
                return

            def _json(self, status, obj):
                data = json.dumps(obj).encode()
                self.send_response(status)
                self.send_header("Content-Type", "application/json")
                self.send_header("Access-Control-Allow-Origin", "*")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)

            def do_OPTIONS(self):
                self.send_response(204)
                self.send_header("Access-Control-Allow-Origin", "*")
                self.send_header("Access-Control-Allow-Headers", "Authorization, Content-Type")
                self.send_header("Access-Control-Allow-Methods", "POST, OPTIONS")
                self.send_header("Content-Length", "0")
                self.end_headers()

            def do_POST(self):
                if self.path.split("?", 1)[0] not in PATHS:
                    self._json(404, {"errcode": "M_UNRECOGNIZED", "error": "unrecognized endpoint"})
                    return
                auth = self.headers.get("Authorization", "")
                if not auth.startswith("Bearer "):
                    self._json(401, {"errcode": "M_MISSING_TOKEN", "error": "missing access token"})
                    return
                token = auth[len("Bearer "):]
                try:
                    length = int(self.headers.get("Content-Length", "0"))
                    body = json.loads(self.rfile.read(length) or b"{}")
                except Exception:
                    self._json(400, {"errcode": "M_NOT_JSON", "error": "invalid JSON body"})
                    return
                try:
                    status, who = call("GET", HOMESERVER + "/_matrix/client/v3/account/whoami", token)
                    if status != 200:
                        self._json(status, who)
                        return
                    user_id = who.get("user_id", "")
                    device_id = who.get("device_id", "")
                    if not user_id or not device_id:
                        self._json(500, {"errcode": "M_UNKNOWN", "error": "whoami returned no user/device"})
                        return
                    openid_url = (
                        HOMESERVER
                        + "/_matrix/client/v3/user/"
                        + urllib.parse.quote(user_id, safe="")
                        + "/openid/request_token"
                    )
                    status, openid = call("POST", openid_url, token, {})
                    if status != 200:
                        self._json(status, openid)
                        return
                    payload = {
                        "room_id": body.get("room_id", ""),
                        "slot_id": body.get("slot_id", ""),
                        "openid_token": openid,
                        "member": {
                            "id": body.get("member_id", ""),
                            "claimed_user_id": user_id,
                            "claimed_device_id": device_id,
                        },
                    }
                    status, out = call("POST", JWT_SERVICE + "/get_token", None, payload)
                    if status != 200 or not out.get("jwt"):
                        self._json(status if status != 200 else 502, out)
                        return
                    self._json(200, {"url": out.get("url", ""), "jwt": out.get("jwt", "")})
                except Exception as exc:
                    self._json(502, {"errcode": "M_UNKNOWN", "error": str(exc)})

        ThreadingHTTPServer(("127.0.0.1", ${toString rtcShimPort}), Handler).serve_forever()
      '';

      sableConfig = pkgs.writeText "sable-config.json" (
        builtins.toJSON {
          defaultHomeserver = 0;
          homeserverList = [ matrixHost ];
          allowCustomHomeservers = true;
        }
      );
      sable = pkgs.nur.repos.linyinfeng.sable-web.overrideAttrs (old: {
        postInstall = ''
          ${old.postInstall or ""}
          ${pkgs.jq}/bin/jq -s '.[0] * .[1]' $out/config.json ${sableConfig} > $out/config.json.tmp
          mv $out/config.json.tmp $out/config.json
        '';
      });
    in
    lib.mkIf cfg.enable {
      services.matrix-continuwuity.package = lib.mkDefault continuwuityPackage;
      services.matrix-continuwuity.extraEnvironment = {
        CONTINUWUITY_MATRIX_RTC__FOCI = "[{ type = \"livekit\", livekit_service_url = \"https://${livekitHost}\" }]";
        CONTINUWUITY_TURN_SECRET_FILE = turnSecretContinuwuity;
        CONTINUWUITY_TURN_TTL = "10800";
        CONTINUWUITY_TURN_URIS = builtins.toJSON [
          "turns:${turnHost}:5349?transport=tcp"
        ];
      };

      liuxu.nixos.caddy = {
        enable = true;
        virtualHosts = {
          continuwuity = {
            hostName = matrixHost;
            extraConfig = ''
              route {
                @rtc_token_shim path /_matrix/client/v1/rtc/livekit/get_token /_matrix/client/unstable/io.element.msc4195/rtc/livekit/get_token /_matrix/client/unstable/org.matrix.msc4195/rtc/livekit/get_token
                reverse_proxy @rtc_token_shim 127.0.0.1:${toString rtcShimPort}

                @rtc_transports path /_matrix/client/v1/rtc/transports
                header @rtc_transports Content-Type application/json
                header @rtc_transports Access-Control-Allow-Origin *
                respond @rtc_transports `{"transports":[{"type":"livekit","url":"wss://${livekitHost}","livekit_service_url":"https://${livekitHost}"}]}` 200

                @rtc_transports_unstable path /_matrix/client/unstable/org.matrix.msc4143/rtc/transports
                header @rtc_transports_unstable Content-Type application/json
                header @rtc_transports_unstable Access-Control-Allow-Origin *
                respond @rtc_transports_unstable `{"rtc_transports":[{"type":"livekit","url":"wss://${livekitHost}","livekit_service_url":"https://${livekitHost}"}]}` 200

                @matrix path /_matrix/* /_continuwuity/* /.well-known/matrix/*
                reverse_proxy @matrix 127.0.0.1:${matrixPort} {
                  header_up X-Forwarded-For {http.request.header.CF-Connecting-IP}
                  header_up X-Forwarded-Proto {scheme}
                }

                root * ${sable}
                try_files {path} /index.html
                file_server
              }
            '';
          };
        };
      };

      systemd.services = {
        continuwuity = {
          after = [ "vaultix-activate.service" ];
          requires = [ "vaultix-activate.service" ];
          restartTriggers = [
            config.vaultix.secrets."continuwuity/turnSecret".file
          ];
        };

        rtc-token-shim = {
          description = "MatrixRTC MSC4195 token shim for Continuwuity";
          after = [
            "continuwuity.service"
            "network-online.target"
          ];
          wants = [ "network-online.target" ];
          wantedBy = [ "multi-user.target" ];
          serviceConfig = {
            ExecStart = "${rtcTokenShim}";
            Restart = "always";
            RestartSec = 3;
            DynamicUser = true;
            NoNewPrivileges = true;
          };
        };
      };

      vaultix = {
        secrets = {
          "continuwuity/turnSecret" = { };
        };
        templates = {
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
