{ lib, pkgs, ... }: {
  here = { };
  programs.npm = {
    enable = true;
    package = pkgs.nodejs_latest;
    settings = {
      prefix = "\${HOME}/.local/share/npm";
    };
  };

  xdg.configFile.pnpm-global-config = {
    target = "pnpm/config.yaml";
    text = builtins.toJSON {
      storeDir = "\${HOME}/.local/share/pnpm/store";
    };
  };

  # Nushell loads home.sessionPath through loadSessionVariables.
  home.sessionPath = lib.mkBefore [
    "\${HOME}/.local/share/pnpm/bin"
    "\${HOME}/.local/share/npm/bin"
  ];

  liuxu.home.preservation.directories = [
    ".cache/node/corepack"
    ".local/share/npm"
    ".local/share/pnpm/store"
  ];
}
