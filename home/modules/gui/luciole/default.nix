# Luciole, a native Wayland file manager from noctalia-dev.
# Source: https://github.com/noctalia-dev/luciole
{
  here,
  lib,
  pkgs,
  ...
}:
let
  toml = pkgs.formats.toml { };
in
{
  here = {
    switch = {
      generate = true;
      default = true;
      premise = [ "gui" ];
    };
    options.settings = lib.mkOption {
      type = toml.type;
      default = {
        schema_version = 1;
        browser = {
          color_scheme = "light";
          show_hidden = true;
          single_click_location_edit = true;
        };
      };
      example = {
        browser = {
          show_hidden = false;
          view_mode = "grid";
        };
      };
      description = lib.liuxu.mkHomeDesc ''
        Base configuration,
          written to `$XDG_CONFIG_HOME/luciole/config.toml` as a read-only store link.
        Luciole never writes this file.
        Settings changed in its GUI go to `settings.toml`,
          which is neither declared here nor preserved,
          so they are lost on the next boot (like noctalia's GUI overrides).
      '';
    };
    apply = {
      # `nixos-26.11` does not package luciole yet, so use the unstable build
      # until the system upgrades to 27.05, then replace this tempFix with
      # the stable package.
      home.packages = [
        (lib.liuxu.tempFix "26.11" pkgs.unstable.luciole)
      ];
      xdg.configFile."luciole/config.toml" = lib.mkIf (here.config.settings != { }) {
        source = toml.generate "luciole-config.toml" here.config.settings;
      };
    };
  };
}
