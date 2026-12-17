{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [ inputs.umbriel.homeModules.default ];

  here = {
    switch.generate = true;
    apply.programs.umbriel = {
      enable = true;
      settings = {
        input =
          let
            pointing = {
              natural_scroll = true;
            };
          in
          {
            mouse = pointing;
            touchpad = pointing;
          };
        appearance =
          let
            fontSize = builtins.floor (config.liuxu.home.gui.a11y.textScale * 10 + 0.5);
          in
          {
            title_bar.font = "sans ${fontSize}";
            tab_bar.font = "sans ${fontSize}";
          };
        general = {
          show_cheatsheet = false;
          autostart = [
            (lib.getExe pkgs.disable-dwt-in-hsr)
            (lib.getExe (
              pkgs.xwayland-xft-dpi.override {
                textScale = config.liuxu.home.gui.a11y.textScale;
              }
            ))
          ];
        };
        workspaces.empty_above = true;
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
        keybinds = {
          "Mod+Equal" = "window-modify-width-right 0.05";
          "Mod+Minus" = "window-modify-width-right -0.05";
          "Mod+M" = "window-toggle-maximize";
          "Mod+F" = "window-toggle-floating";
        };
        # Optional import still unsupported in this version.
        include.optional.files = [ "~/.config/umbriel/disable-dwt-in-hsr.toml" ];
      };
    };
  };
}
