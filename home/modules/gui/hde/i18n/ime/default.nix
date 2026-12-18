{
  config,
  lib,
  pkgs,
  ...
}:
{
  here = { };
  config = lib.mkIf config.liuxu.home.internal.final.gui.enable {
    i18n.inputMethod = {
      enable = true;
      type = "fcitx5";
      fcitx5 = {
        waylandFrontend = true;
        addons = with pkgs; [
          fcitx5-gtk
          fcitx5-rose-pine
          fcitx5-pinyin-zhwiki
          fcitx5-pinyin-moegirl
          fcitx5-pinyin-minecraft
          kdePackages.fcitx5-qt
          kdePackages.fcitx5-chinese-addons
          libsForQt5.fcitx5-qt
        ];
        settings = {
          inputMethod = {
            GroupOrder."0" = "Default";
            "Groups/0" = {
              Name = "Default";
              "Default Layout" = "us";
              DefaultIM = "shuangpin";
            };
            "Groups/0/Items/0".Name = "keyboard-us";
            "Groups/0/Items/1".Name = "shuangpin";
          };
          globalOptions = {
            Behavior = {
              # It needs string, otherwise it will break.
              # What a hell?
              AllowInputMethodForPassword = "True";
            };
            "Behavior/DisabledAddons" = {
              "0" = "clipboard";
            };
            # Free Win + Space.
            Hotkey = {
              EnumerateGroupForwardKeys = "";
              EnumerateGroupBackwardKeys = "";
            };
            # Switch
            "Hotkey/TriggerKeys" = {
              "0" = "Super+space";
            };
            # Temporary switch
            "Hotkey/AltTriggerKeys" = {
              "0" = "Shift_L";
              # Right Shift
              "1" = "Shift+Shift_R";
            };
          };
          addons = {
            classicui.globalSection =
              let
                fontSize = builtins.floor (config.liuxu.home.gui.a11y.textScale * 12 + 0.5);
              in
              {
                Font = "Sans ${fontSize}";
                MenuFont = "Sans ${fontSize}";
                TrayFont = "Sans Bold ${fontSize}";
                TrayOutlineColor = "#575279";
                TrayTextColor = "#575279";
                PreferTextIcon = "True"; # Tray
                Theme = "rose-pine-dawn";
                DarkTheme = "rose-pine-moon";
                UseDarkTheme = "True"; # Theme auto switch
              };
            punctuation.globalSection.TypePairedPunctuationsTogether = "True";
            chttrans.globalSection = {
              OpenCCS2TProfile = "s2twp.json";
              OpenCCT2SProfile = "tw2sp.json";
            };
            pinyin.globalSection = {
              ShuangpinProfile = "MS";
              CloudPinyinEnabled = "True";
              PreeditCursorPositionAtBeginning = "False";
            };
          };
        };
      };
    };
    # Fcitx ships an XDG autostart entry while Home Manager also starts
    # fcitx5-daemon.service. Hide the entry so only the systemd unit runs;
    # otherwise the two race for the D-Bus name and one exits.
    xdg.configFile."autostart/org.fcitx.Fcitx5.desktop" = {
      force = true;
      text = ''
        [Desktop Entry]
        Type=Application
        Name=Fcitx 5
        Hidden=true
        X-GNOME-Autostart-enabled=false
      '';
    };
    systemd.user.services.fcitx5-daemon.Service = {
      # Input handling has to share the privileged session slice with the
      # compositor so it stays responsive when other tasks saturate the CPUs.
      Slice = "session.slice";
    };
    home.file.fcitx5-punctuations = {
      force = true;
      source = ./punctuations.conf;
      target = ".local/share/fcitx5/punctuation/punc.mb.zh_CN";
    };
    # Fcitx5
    # It will be tmpfiles here,
    # so this dir should be persist,
    # otherwise it will failed to update dict files.
    liuxu.home.preservation.directories = lib.singleton ".local/share/fcitx5/pinyin";
  };
}
