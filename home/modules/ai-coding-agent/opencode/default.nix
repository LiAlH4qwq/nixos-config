{
  inputs,
  lib,
  osConfig,
  pkgs,
  ...
}:
{
  imports = [ inputs.opencode-sanitizer.homeModules.default ];

  here = {
    switch.generate = true;
    apply = {
      programs = {
        opencode = {
          enable = true;
          enableMcpIntegration = true;
          skills.nushell = "${pkgs.nushell-skill}/share/nushell-skill/skills/nushell";
          settings = {
            update = "disable";
            model = "command-code/deepseek/deepseek-v4.1-flash";
            providers = {
              deepseek.models."deepseek-v4-pro".disabled = true;
              command-code = {
                package = "aisdk:@ai-sdk/openai-compatible";
                name = "Command Code";
                settings.baseURL = "https://api.commandcode.ai/provider/v1";
                models."deepseek/deepseek-v4.1-flash" = {
                  name = "DeepSeek V4.1 Flash (Command Code)";
                  limit = {
                    # dsv41f (DeepSeek V4.1 Flash latest) becomes unreliable
                    # near its full 1M window; cap the effective context at 50%.
                    context = 500000;
                    output = 65536;
                  };
                  capabilities = {
                    reasoning.supported = true;
                    input = [
                      "text"
                      "image"
                    ];
                    output = [ "text" ];
                  };
                  cost = {
                    input = 0.15;
                    output = 0.6;
                    cache = {
                      read = 0.003;
                      write = 0;
                    };
                  };
                };
              };
            };
            permissions =
              let
                roDirs = [
                  "/etc/*"
                  "/nix/store/*"
                  "/run/booted-system/*"
                  "/run/current-system/*"
                ];
                rwDirs = [
                  "/sys/*"
                  "/tmp/*"
                ];
                mkRules =
                  action: effect: dirs:
                  map (resource: { inherit action resource effect; }) dirs;
              in
              mkRules "external_directory" "allow" (roDirs ++ rwDirs) ++ mkRules "edit" "deny" roDirs;
          };
        };
        mcp = {
          enable = true;
          servers.nixos.command = lib.getExe <| pkgs.mcp-nixos;
        };
      };

      services.opencode-sanitizer.opencode.enable = true;

      systemd.user.services.opencode-secrets = {
        Install.WantedBy = [ "default.target" ];
        Service = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart =
            let
              secrets = osConfig.vaultix.templates."opencode/auth.json".path;
            in
            lib.getExe
            <| pkgs.writers.writeNuBin "opencode-secrets" ''
              open -r ${secrets} | save -rf ~/.local/share/opencode/auth.json
            '';
        };
      };

      liuxu.home.preservation =
        let
          withOpdir = x: ".local/share/opencode/${x}";
        in
        {
          directories = map withOpdir [ "snapshot" ];
          files = map withOpdir [
            "opencode.db"
            "opencode.db-wal"
          ];
        };
    };
  };
}
