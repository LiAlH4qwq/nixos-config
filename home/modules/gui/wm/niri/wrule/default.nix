{
  config,
  lib,
  ...
}:
{
  here = { };
  config = lib.mkIf config.liuxu.home.gui.niri.enable {
    tessera.settings.window-rule.steam-proton = {
      match = {
        app_id = "steam_proton";
        title = "崩坏：星穹铁道";
      };
      default_fullscreen = true;
    };
  };
}
