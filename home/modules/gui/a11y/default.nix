{
  config,
  lib,
  ...
}:
{
  here.options.textScale =
    let
      desc = lib.liuxu.mkHomeDesc;
    in
    lib.mkOption {
      type = lib.types.numbers.between 1.0 4.0;
      default = 1.0;
      example = 1.2;
      description = desc ''
        Text-only scale factor, the equivalent of GNOME's "Large Text"
        (`org.gnome.desktop.interface text-scaling-factor`).
        Toolkits that cannot read that dconf key (Qt, kitty, Noctalia, fcitx5)
        read this option instead, so text sizes in other modules should stay
        relative to it rather than hard-coded.
      '';
    };

  config = lib.mkIf config.liuxu.home.internal.final.gui.enable (
    let
      scale = config.liuxu.home.gui.a11y.textScale * 1.0;
      dpi = 96 * scale;
      dpiPx = builtins.floor (dpi + 0.5);
      xftDpi = builtins.floor (dpi * 1024 + 0.5);
    in
    {
      # GTK 3 reads this directly; GTK 4 reads it through the Settings portal,
      # which Umbriel and Niri both serve through xdg-desktop-portal-gtk.
      # The base sizes match the previous Fedora GNOME setup (Sans 12 and
      # Monospace 12); textScale multiplies them at the toolkit level.
      dconf.settings."org/gnome/desktop/interface" = {
        text-scaling-factor = scale;
        font-name = "Sans 12";
        document-font-name = "Sans 12";
        monospace-font-name = "Monospace 12";
      };

      # Fallback for GTK 4 when the Settings portal is unavailable, and for
      # GTK 3 before the dconf database is readable.
      gtk = {
        gtk3.extraConfig.gtk-xft-dpi = xftDpi;
        gtk4.extraConfig.gtk-xft-dpi = xftDpi;
      };

      # Qt ignores GTK settings; QT_FONT_DPI scales point-sized fonts without
      # touching widget metrics.
      home.sessionVariables.QT_FONT_DPI = "${dpiPx}";
      # Noctalia starts applications as systemd user services, so they inherit
      # the user manager environment instead of the compositor's.
      systemd.user.sessionVariables.QT_FONT_DPI = "${dpiPx}";
    }
  );
}
