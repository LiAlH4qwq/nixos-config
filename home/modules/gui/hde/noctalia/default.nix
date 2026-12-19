{
  config,
  inputs,
  lib,
  pkgs,
  root,
  ...
}:
{
  here = { };
  imports = [
    inputs.noctalia.homeModules.default
  ];

  config = lib.mkIf config.liuxu.home.internal.final.gui.enable {
    programs.noctalia = {
      enable = true;
      systemd.enable = true;
      settings = {
        accessibility.font_scale = config.liuxu.home.gui.a11y.textScale;
        weather.enabled = false;
        osd.position = "bottom_center";
        shell = {
          polkit_agent = true;
          telemetry_enabled = true;
          screen_time_enabled = true;
          settings_show_advanced = true;
          launch_apps_as_systemd_services = true;
          screenshot = {
            directory = "~/Pictures/Screenshots";
          };
        }
        // lib.optionalAttrs (config.liuxu.home.id != null) { avatar_path = config.liuxu.home.id.avatar; };
        theme = {
          builtin = "Rosé Pine";
          mode = "auto";
        };
        wallpaper =
          let
            dir = "~/Pictures/Wallpapers";
            file = "${dir}/rainy-everything-in-the-night.png";
          in
          {
            directory = dir;
            default.path = file;
            last.path = file;
          };
        control_center.shortcuts = map (e: { type = e; }) [
          "wifi"
          "bluetooth"
          "notification" # DND
          "caffeine"
          "dark_mode"
          "power_profile"
        ];
      };
    };
    systemd.user.services.noctalia = {
      Unit = {
        PartOf = [
          "pipewire.service"
          "wireplumber.service"
        ];
        After = [
          "pipewire.service"
          "wireplumber.service"
        ];
      };
      Service =
        let
          # Noctalia keeps caffeine only in memory, so a service restart during
          # a switch turns it off. Save it while the old instance still holds
          # its logind idle inhibitor, then replay it once the new instance's
          # IPC socket accepts commands. The flag lives in XDG_RUNTIME_DIR so it
          # survives restarts in the same login session but not logout/reboot.
          stateFile = ''$"($env.XDG_RUNTIME_DIR)/noctalia-caffeine.state"'';
          writeStateScript =
            name: script:
            pkgs.writers.writeNuBin name {
              makeWrapperArgs = [
                "--prefix"
                "PATH"
                ":"
                (lib.makeBinPath [
                  config.programs.noctalia.package
                  pkgs.systemd
                  pkgs.uutils-coreutils-noprefix
                ])
              ];
            } script;
          saveCaffeine = writeStateScript "noctalia-save-caffeine" ''
            let result = (^systemd-inhibit --list --no-pager --no-legend --who=noctalia --what=idle --why=Caffeine --mode=block | complete)
            let active = (($result.exit_code == 0) and (($result.stdout | str trim) != ""))
            $"(if $active { 1 } else { 0 })\n" | save --force ${stateFile}
          '';
          restoreCaffeine = writeStateScript "noctalia-restore-caffeine" ''
            if not (${stateFile} | path exists) { exit 0 }
            let saved = (open ${stateFile} | str trim)
            if $saved != "1" {
              rm -f ${stateFile}
              exit 0
            }
            for _ in 0..149 {
              if (^noctalia msg caffeine-enable | complete | get exit_code) == 0 {
                rm -f ${stateFile}
                exit 0
              }
              sleep 200ms
            }
            print -e "noctalia did not accept caffeine-enable within 30s"
          '';
        in
        {
          # The upstream module sets Type=notify, but noctalia does not send
          # READY=1 reliably (plugin/network work can exceed the 90s start
          # timeout), which makes systemd kill and restart it forever.
          Type = lib.mkForce "simple";
          ExecStartPre = [
            (
              lib.getExe
              <|
                pkgs.writers.writeNuBin "noctalia-wait-networkmanager"
                  {
                    makeWrapperArgs = [
                      "--prefix"
                      "PATH"
                      ":"
                      (lib.makeBinPath [
                        pkgs.systemd
                        pkgs.uutils-coreutils-noprefix
                      ])
                    ];
                  }
                  ''
                    for _ in 0..149 {
                      if (^busctl --system status org.freedesktop.NetworkManager | complete | get exit_code) == 0 {
                        exit 0
                      }
                      sleep 200ms
                    }
                    print -e "NetworkManager not on the system bus after 30s; starting noctalia anyway"
                  ''
            )
          ];
          ExecStartPost = [ (lib.getExe restoreCaffeine) ];
          ExecStop = [ (lib.getExe saveCaffeine) ];
        };
    };
    home.file.wallpaper = {
      target = "Pictures/Wallpapers/rainy-everything-in-the-night.png";
      source = "${root}/assets/rainy-everything-in-the-night.png";
    };
    liuxu.home.preservation = {
      directories = [ ".local/state/noctalia/clipboard" ];
      files = [
        ".local/state/noctalia/notification_history.json"
        ".local/state/noctalia/recently_used.json"
        ".local/state/noctalia/screen_time.json"
        ".local/state/noctalia/usage_counts.json"
      ];
    };
    systemd.user.tmpfiles.rules = [ "f %h/.local/state/noctalia/.setup-complete - - - - -" ];
  };
}
