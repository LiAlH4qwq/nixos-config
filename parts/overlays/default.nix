{
  inputs,
  lib,
  root,
  withSystem,
  ...
}:
{
  flake.overlays.default =
    final: prev:
    let
      inherit (perSys) config;
      perSys = withSystem prev.stdenv.hostPlatform.system (
        { extendModules, ... }:
        extendModules {
          modules = [
            {
              _module.args = {
                pkgs = lib.mkForce prev;
                final = lib.mkForce final;
              };
            }
          ];
        }
      );

      # Sable Next pins audiofox to a Codeberg git revision, but codeberg.org
      # answers git fetches with 504, so CI cannot vendor the dependency.
      # Build the same crate version from crates.io instead.
      baseSable = inputs.sable.packages.${prev.stdenv.hostPlatform.system};
      sableSrc = prev.applyPatches {
        name = "sable-src-audiofox-crates-io";
        src = baseSable.sable-unwrapped.src;
        patches = [ (root + /packages/sable-next/audiofox-crates-io.patch) ];
      };
      sableUnwrapped = baseSable.sable-unwrapped.overrideAttrs (old: {
        src = sableSrc;
        cargoDeps = prev.rustPlatform.fetchCargoVendor {
          src = sableSrc;
          hash = "sha256-X2e31RG82ZIiX5MLsHDBwJUwWVOu3UIlmKtpavGqnnc=";
        };
        pnpmDeps = old.pnpmDeps;
      });
    in
    {
      unstable = import inputs.nixpkgs-unstable (
        if prev.stdenv.hostPlatform.system == prev.stdenv.buildPlatform.system then
          {
            inherit (prev) config;
            system = prev.stdenv.hostPlatform.system;
          }
        else
          {
            inherit (prev) config;
            localSystem = prev.stdenv.buildPlatform;
            crossSystem = prev.stdenv.hostPlatform;
          }
      );
      activate-linux-watermark = config.packages.activate-linux-watermark;
      bottles = prev.bottles.override { removeWarningPopup = true; };
      btop-theme-rose-pine-dawn = config.packages.btop-theme-rose-pine-dawn;
      dangling-checker = config.packages.dangling-checker;
      disable-dwt-in-hsr = config.packages.disable-dwt-in-hsr;
      # `discourse-assets` bundles every plugin's JS with a hard-coded 120s
      # MiniRacer timeout; `discourse-ai` exceeds it on this machine, and a
      # timeout fails the whole system build. The assets and the app derivation
      # both take their tree from the package's `fetchFromGitHub` argument, so
      # wrapping that patches both.
      discourse = prev.discourse.override {
        fetchFromGitHub =
          args:
          if (args.repo or "") != "discourse" then
            prev.fetchFromGitHub args
          else
            prev.runCommandLocal "discourse-src-${args.rev or "patched"}" { } ''
              cp -r ${prev.fetchFromGitHub args} $out
              chmod -R u+w $out
              substituteInPlace $out/lib/plugin/js_manager.rb \
                --replace-fail "AssetProcessor.timeout = 120_000" "AssetProcessor.timeout = 900_000"
            '';
      };
      discourse-liuxu = config.packages.discourse-liuxu;
      fcitx5-pinyin-moegirl = config.packages.fcitx5-pinyin-moegirl;
      fcitx5-pinyin-zhwiki = config.packages.fcitx5-pinyin-zhwiki;
      kill-focused-window = config.packages.kill-focused-window;
      nushell-skill = config.packages.nushell-skill;
      pi-catppuccin-latte = config.packages.pi-catppuccin-latte;
      # nixos-26.11's qq points at a removed download; use the rolling source.
      qq = prev.qq.overrideAttrs (old: {
        inherit (final.unstable.qq) name version src;
      });
      rose-pine-gtk-theme = config.packages.rose-pine-gtk-theme;
      sable-next = baseSable.sable.override { sable-unwrapped = sableUnwrapped; };
      sable-next-desktop = baseSable.sable-desktop.override {
        sable-unwrapped = sableUnwrapped;
        src = sableSrc;
      };
      sable-next-unwrapped = sableUnwrapped;
      soulsteads-messaging = config.packages.soulsteads-messaging;
      waydroid-lineage-vanilla = config.packages.waydroid-lineage-vanilla;
      wechat = prev.symlinkJoin {
        name = "wechat-${prev.wechat.version}";
        paths = [ prev.wechat ];
        nativeBuildInputs = [ prev.makeWrapper ];
        postBuild = ''
          wrapProgram $out/bin/wechat \
            --set QT_IM_MODULE fcitx \
            --set XMODIFIERS @im=fcitx
        '';
        meta = prev.wechat.meta;
      };
      wpsoffice-cn = prev.wpsoffice-cn.overrideAttrs (old: {
        nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ prev.makeWrapper ];
        postFixup = ''
          ${old.postFixup or ""}
          for p in $out/bin/*; do
            wrapProgram "$p" \
              --set QT_IM_MODULE fcitx
          done
        '';
      });
      xwayland-xft-dpi = config.packages.xwayland-xft-dpi;
    };
}
