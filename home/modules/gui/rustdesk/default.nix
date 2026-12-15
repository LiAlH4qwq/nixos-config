{
  lib,
  pkgs,
  ...
}:
{
  here = {
    switch.generate = true;
    apply =
      let
        # Upstream no longer ships the sciter client for desktop Linux, and
        # `nixos-26.11` only carries rustdesk-flutter 1.5.0, so take the
        # current Flutter client from the unstable overlay.
        rustdesk = pkgs.unstable.rustdesk-flutter;
      in
      {
        home.packages = [ rustdesk ];

        # Autostart in the session, minimized to the tray.
        liuxu.home.gui.wm.autostart = [
          [
            (lib.getExe rustdesk)
            "--tray"
          ]
        ];

        # RustDesk keeps its id, keys and permanent password here;
        # persist so unattended access survives.
        liuxu.home.preservation.directories = [
          ".config/rustdesk"
          ".local/share/rustdesk"
        ];
      };
  };
}
