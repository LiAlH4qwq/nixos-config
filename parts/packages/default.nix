{
  inputs,
  lib,
  root,
  ...
}:
{
  perSystem =
    { pkgs, system, ... }:
    let
      # fcitx5-pinyin-moegirl is unfree (CC-BY-NC-SA-3.0); the NixOS hosts allow
      # unfree globally, so the flake package output must do the same.
      pkgsWithUnfree = import inputs.nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
    in
    {
      packages = {
        activate-linux-watermark = pkgs.callPackage (root + /packages/activate-linux-watermark) { };
        btop-theme-rose-pine-dawn = pkgs.callPackage (root + /packages/btop-theme-rose-pine-dawn) { };
        dangling-checker = pkgs.callPackage (root + /packages/dangling-checker) { };
        disable-dwt-in-hsr = pkgs.callPackage (root + /packages/disable-dwt-in-hsr) { };
        discourse-liuxu = pkgs.callPackage (root + /packages/discourse-liuxu) { };
        discourse-matrix-bridge = pkgs.callPackage (root + /packages/discourse-matrix-bridge) { };
        fcitx5-pinyin-moegirl = pkgsWithUnfree.callPackage (root + /packages/fcitx5-pinyin-moegirl) { };
        fcitx5-pinyin-zhwiki = pkgs.callPackage (root + /packages/fcitx5-pinyin-zhwiki) { };
        kill-focused-window = pkgs.callPackage (root + /packages/kill-focused-window) { };
        matrix-relay-bridge = pkgs.callPackage (root + /packages/matrix-relay-bridge) { };
        nushell-skill = pkgs.callPackage (root + /packages/nushell-skill) { };
        pi-catppuccin-latte = pkgs.callPackage (root + /packages/pi-catppuccin-latte) { };
        rose-pine-gtk-theme = pkgs.callPackage (root + /packages/rose-pine-gtk-theme) { };
        soulsteads-messaging = pkgs.callPackage (root + /packages/soulsteads-messaging) { };
        xwayland-xft-dpi = pkgs.callPackage (root + /packages/xwayland-xft-dpi) { };
      }
      // lib.optionalAttrs (system == "x86_64-linux") {
        # The images are x86_64-only (`meta.platforms`), so only expose the
        # package there; otherwise `nix flake check --all-systems` fails while
        # evaluating `packages.<other-system>.waydroid-lineage-vanilla`.
        waydroid-lineage-vanilla = pkgs.callPackage (root + /packages/waydroid-lineage-vanilla) { };
      };
    };
}
