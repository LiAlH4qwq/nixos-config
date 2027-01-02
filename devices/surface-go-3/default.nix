{
  lib,
  pkgs,
  scopes,
  ...
}:
{
  imports = [
    (lib.nix-tree-modules.mkTree {
      inherit scopes;
      scopeName = "device";
      dir = ./fs;
      base = [ "fs" ];
    })
    (lib.nix-tree-modules.mkTree {
      inherit scopes;
      scopeName = "device";
      dir = ./users;
      base = [ "users" ];
    })
  ];

  liuxu = {
    nixos = {
      bluetooth.enable = true;
      brightness.enable = true;
      btrbk.enable = false;
      cloudflare-cli.accountId = "6caa01a8265fdec3270bbbd01ddab993";
      flatpak.enable = true;
      kernel.params = [
        # Surface Go 3's UCSI ACPI driver fails to initialize and leaves the
        # battery stuck at "not charging"; blacklisting it restores charging.
        # USB-C port status is no longer reported, which is preferable to the
        # battery not charging at all.
        "modprobe.blacklist=ucsi_acpi"
        # Use S3 instead of s2idle; the Surface Go 3 drains heavily in s2idle.
        "mem_sleep_default=deep"
      ];
      laptop.enable = true;
      network.song-of-welkin-moon.enable = true;
      podman.enable = true;
      secureboot.enable = true;
      # TLP is known to misbehave on Surface devices; keep power-profiles-daemon.
      tlp.enable = false;
      vaultix = {
        hostPubkey = ./vaultix-host.pub;
        localMachine = {
          beforeUserborn = [ "users/lialh4/hashedPassword" ];
          secrets = {
            "users/lialh4/hashedPassword" = { };
            "pin/users/lialh4/hashedPassword" = { };
          };
        };
      };
    };
    system.version-when-installed = "26.11";
  };

  # Surface Go 3 has no fan, so thermal management matters more than usual.
  # Load the CPU sensors before thermald starts probing for them.
  boot.kernelModules = [
    "coretemp"
    "intel_rapl_msr"
  ];
  hardware.sensor.iio.enable = true;
  services.thermald.enable = true;

  services.logind.settings.Login = {
    HandlePowerKey = "suspend";
    # The Surface Go 3 has no lid switch, but the Type Cover can detach.
    HandleLidSwitch = "suspend";
    HandleLidSwitchExternalPower = "suspend";
    HandleLidSwitchDocked = "suspend";
  };

  home-manager.sharedModules = [
    (
      let
        wvkbdToggle = pkgs.writers.writeBashBin "wvkbd-toggle" ''
          exec ${lib.getExe' pkgs.procps "pkill"} -RTMIN -x wvkbd-mobintl
        '';
      in
      {
        # The built-in panel is the only output; touch and pen must map to it.
        liuxu.home.gui.umbriel.settings = {
          output.eDP-1.scale = 1.5;
          input.touch.map_to_output = "eDP-1";
          input.tablet.map_to_output = "eDP-1";
        };

        # Fcitx5 already owns the seat's input-method-v2 slot, so an on-screen
        # keyboard that binds that protocol (squeekboard, wvkbd --auto) would
        # break Chinese input. wvkbd in plain mode uses virtual-keyboard-v1
        # instead, and its key events go through Fcitx5 normally. Start hidden
        # and toggle it from the Noctalia session menu.
        home.packages = [
          pkgs.wvkbd
          wvkbdToggle
        ];
        liuxu.home.gui.wm.autostart = [
          [
            (lib.getExe pkgs.wvkbd)
            "-H"
            "400"
            "-L"
            "400"
            "--hidden"
          ]
        ];
        programs.noctalia.settings = {
          shell.session.actions = [
            {
              action = "command";
              command = lib.getExe wvkbdToggle;
              label = "On-screen keyboard";
              glyph = "keyboard";
              shortcut = "7";
            }
          ];
          control_center.shortcuts = lib.mkForce (
            map (type: { inherit type; }) [
              "wifi"
              "bluetooth"
              "notification"
              "caffeine"
              "power_profile"
              "session"
            ]
          );
        };
      }
    )
  ];
}
