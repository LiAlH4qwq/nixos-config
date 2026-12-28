{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
{
  here = { };
  config = lib.mkIf config.liuxu.home.internal.final.gui.enable (
    let
      cpSettings = {
        # The proxy maps domains to FakeIP addresses, which Firefox's Local
        # Network Access checks mistake for local/private network targets and
        # block or prompt unexpectedly. Disable LNA for both Firefox and Zen.
        settings."network.lna.enabled" = false;
        # Use Kiss Translator instead of the browser's built-in translation UI.
        settings."browser.translations.enable" = false;
        search = {
          force = true;
          default = "ddg";
          engines =
            let
              flake-icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
              # search.nixos.org only indexes released versions plus
              # `unstable`. Released channels are named after the nixpkgs
              # release (e.g. "26.11"); nixpkgs-unstable reports the upcoming
              # release (e.g. "27.05"), which has no channel until it is
              # released, so search `unstable` while the system tracks that
              # cycle.
              channel =
                let
                  release = lib.trivial.release;
                in
                if release == inputs.nixpkgs-unstable.lib.trivial.release then "unstable" else release;
            in
            {
              nixos-packages = {
                name = "NixOS Packages";
                definedAliases = [
                  "@pkg"
                  "@pkgs"
                  "@nixpkgs"
                  "@pack"
                  "@packs"
                  "@package"
                  "@packages"
                ];
                icon = flake-icon;
                urls = [
                  {
                    template = "https://search.nixos.org/packages";
                    params = [
                      (lib.nameValuePair "channel" channel)
                      (lib.nameValuePair "query" "{searchTerms}")
                    ];
                  }
                ];
              };
              nixos-options = {
                name = "NixOS Options";
                definedAliases = [
                  "@os"
                  "@nixos"
                  "@system"
                ];
                icon = flake-icon;
                urls = [
                  {
                    template = "https://search.nixos.org/options";
                    params = [
                      (lib.nameValuePair "channel" channel)
                      (lib.nameValuePair "type" "options")
                      (lib.nameValuePair "query" "{searchTerms}")
                    ];
                  }
                ];

              };
              home-manager-options = {
                name = "Home Manager Options";
                definedAliases = [ "@home" ];
                icon = flake-icon;
                urls = [
                  {
                    template = "https://search.nixos.org/options";
                    params = [
                      (lib.nameValuePair "channel" channel)
                      (lib.nameValuePair "type" "options")
                      (lib.nameValuePair "source" "home_manager")
                      (lib.nameValuePair "query" "{searchTerms}")
                    ];
                  }
                ];
              };
              noogle = {
                name = "Noogle";
                definedAliases = [ "@noogle" ];
                icon = flake-icon;
                urls = [
                  {
                    template = "https://noogle.dev/q";
                    params = [ (lib.nameValuePair "term" "{searchTerms}") ];
                  }
                ];
              };
              bilibili = {
                name = "Bilibili";
                definedAliases = [
                  "@bili"
                  "@bilibili"
                ];
                icon = "https://www.bilibili.com/favicon.ico";
                urls = [
                  {
                    template = "https://search.bilibili.com/all";
                    params = [ (lib.nameValuePair "keyword" "{searchTerms}") ];
                  }
                ];
              };
            };
        };
        extensions.packages = with pkgs.firefox-addons; [
          #onepassword-password-manager
          bitwarden
          kiss-translator
        ];
      };
    in
    {
      programs = {
        firefox = {
          enable = true;
          # Use the XDG path to suppress the legacy-path warning when the
          # state version is 25.11.
          configPath = "${config.xdg.configHome}/mozilla/firefox";
          profiles.default = cpSettings;
        };
        zen-browser.profiles.default = lib.mkIf config.liuxu.home.internal.final.gui.zen.enable cpSettings;
      };
      liuxu.home.preservation.directories = [ ".config/mozilla/firefox/default" ];
    }
  );
}
