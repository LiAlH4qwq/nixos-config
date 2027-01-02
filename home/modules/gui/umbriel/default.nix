{
  config,
  lib,
  pkgs,
  ...
}:
{
  here = {
    switch.generate = true;
    options.settings =
      let
        desc = lib.liuxu.mkHomeDesc;
      in
      lib.mkOption {
        type = (pkgs.formats.toml { }).type;
        default = { };
        description = desc ''
          Umbriel-specific TOML overrides merged into tessera.umbriel.settings.
        '';
      };
    apply = {
      tessera.umbriel.enable = true;
      tessera.settings = {
        input.touchpad.natural_scroll = true;
        layout.empty-workspace-above-first = true;
      };
      tessera.umbriel.includes = [
        {
          optional = true;
          source = "~/.config/umbriel/disable-dwt-in-hsr.toml";
        }
      ];
      liuxu.home.gui.umbriel.settings = {
        input = {
          mouse.natural_scroll = true;
          touchpad = {
            tap = true;
            tap_and_drag = true;
            drag_lock = "timeout";
          };
          # Touchscreens and pens are enabled by default; keep them on so a
          # device that only has a touch panel remains usable.
          touch.enabled = true;
          tablet.enabled = true;
        };
        appearance =
          let
            fontSize = builtins.floor (config.liuxu.home.gui.a11y.textScale * 10 + 0.5);
          in
          {
            title_bar.font = "sans ${fontSize}";
            tab_bar.font = "sans ${fontSize}";
          };
        general.show_cheatsheet = false;
        keybinds = {
          "Mod+Equal" = "window-modify-width-right 0.05";
          "Mod+Minus" = "window-modify-width-right -0.05";
        };
        window_rule = [
          {
            # The Waydroid toplevel is created by the container's HWC service
            # and never requests activation, so Umbriel would otherwise place
            # it off-screen without scrolling to it.
            match.app_id = "^Waydroid$";
            default_focused = true;
          }
          {
            # Bitwarden's SSH-agent approval prompt requests focus through
            # xdg-activation without an input-backed token (the Electron main
            # process has no source surface). Umbriel's default policy turns
            # that into an urgency hint only, leaving the prompt unfocused on
            # its workspace until it is switched to by hand.
            match.app_id = "^bitwarden$";
            focus_on_activate = true;
          }
        ];
      };
      tessera.umbriel.settings = config.liuxu.home.gui.umbriel.settings;
    };
  };
}
