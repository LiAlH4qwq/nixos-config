{
  lib,
  osConfig,
  pkgs,
  ...
}:
{
  here = {
    switch.generate = true;
    apply = {
      home = {
        packages = [ pkgs.pi-catppuccin-latte ];
        file = {
          pi-coding-agent-settings = {
            target = ".pi/agent/settings.json";
            text = builtins.toJSON {
              lastChangelogVersion = pkgs.pi-coding-agent.version;
              packages = map (x: "npm:${x}") (
                (map (x: "pi-${x}") [
                  "commandcode-provider"
                  "mcp-adapter"
                  "open-tui"
                  "subagents"
                  "web-access"
                ])
                ++ (map (x: "@juicesharp/rpiv-${x}") [
                  "ask-user-question"
                  "todo"
                ])
                ++ [
                  "catppuccin-pi-theme"
                  "@narumitw/pi-plan-mode"
                ]
              );
              enableAnalytics = true;
              theme = "catppuccin-latte";
              defaultProvider = "commandcode";
              defaultModel = "deepseek/deepseek-v4.1-flash";
              enabledModels = [
                "deepseek/deepseek-flash"
                "commandcode/deepseek/deepseek-v4.1-flash"
              ];
            };
          };
          pi-coding-agent-models = {
            target = ".pi/agent/models.json";
            text = builtins.toJSON {
              "$schema" = "https://pi.dev/schemas/models.schema.json";
              providers.commandcode.modelOverrides."deepseek/deepseek-v4.1-flash".contextWindow = 500000;
            };
          };
        };
      };

      services.opencode-sanitizer.pi-coding-agent.enable = true;

      systemd.user.services.pi-coding-agent-secrets = {
        Install.WantedBy = [ "default.target" ];
        Service = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart =
            let
              secrets = osConfig.vaultix.templates."pi-coding-agent/auth.json".path;
            in
            lib.getExe
            <| pkgs.writers.writeNuBin "pi-coding-agent-secrets" ''
              open -r ${secrets} | save -rf ~/.pi/agent/auth.json
            '';
        };
      };
    };
  };
}
