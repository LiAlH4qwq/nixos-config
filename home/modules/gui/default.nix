{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}:
{
  here = {
    switch = {
      generate = true;
      default = true;
      premise = {
        any = [
          [
            "here"
            "niri"
          ]
          [
            "here"
            "umbriel"
          ]
        ];
      };
    };
    apply = {
      home = {
        sessionVariables = {
          NIXOS_OZONE_WL = 1;
          SSH_AUTH_SOCK = "\${HOME}/.bitwarden-ssh-agent.sock";
        };
        # These programs hasn't been availible as programs config. :(
        packages = with pkgs; [
          nautilus # explorer.exe
          mission-center # taskmgr.exe
          gnome-text-editor # notepad.exe
          gnome-calculator # calc.exe
          clementine # Music player
          clapper # Video player
          loupe # Image viewer
          valuta # Currency converter
          wev # Input inspect
          telegram-desktop # Telegram
        ];
      };

      # The SSH agent (SSH_AUTH_SOCK below) is served by the Bitwarden
      # desktop app, so it has to be running in the session to accept requests.
      liuxu.home.gui.wm.autostart = [
        "bitwarden"
        [ (lib.getExe pkgs.disable-dwt-in-hsr) ]
        [
          (lib.getExe (
            pkgs.xwayland-xft-dpi.override {
              textScale = config.liuxu.home.gui.a11y.textScale;
            }
          ))
        ]
      ];

      liuxu.home.preservation = {
        directories = [
          ".config/Clementine" # Clementine
          {
            # TPM2-sealed `oo7.keyring-encryption-password` systemd
            # credential, which lets oo7-daemon unlock the login keyring
            # without the display manager. Host-bound, so it is re-created
            # per machine instead of being declared here.
            directory = ".config/credstore.encrypted";
            mode = "0700";
          }
          ".local/share/keyrings" # Secret Service (gnome-keyring / oo7)
          ".local/share/TelegramDesktop" # Telegram

          # CEF
          ".config/1Password"
          ".config/Bitwarden"
        ];

        files = [
          ".config/gtk-3.0/bookmarks" # Gtk file bookmarks
        ]
        ++ lib.optional osConfig.liuxu.nixos.virtualbox.enable ".config/VirtualBox/VirtualBox.xml"; # Virtualbox
      };
    };
  };
}
