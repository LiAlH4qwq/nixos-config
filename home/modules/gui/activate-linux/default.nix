# Easter egg: a Windows 7 style "Activate Linux" watermark on the desktop.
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
      premise = [ "gui" ];
    };
    options =
      let
        desc = lib.liuxu.mkHomeDesc;
      in
      {
        title = lib.mkOption {
          type = lib.types.singleLineStr;
          default = "NixOS";
          example = "Activate Windows";
          description = desc "First line of the watermark.";
        };
        build = lib.mkOption {
          type = lib.types.singleLineStr;
          default = "内部版本 ${osConfig.system.nixos.release}";
          example = "内部版本 26.11";
          description = desc "Build line of the watermark.";
        };
        notice = lib.mkOption {
          type = lib.types.singleLineStr;
          default = "该副本符合 MIT 协议";
          example = "该副本符合 MIT 协议";
          description = desc "Notice line of the watermark.";
        };
        layer = lib.mkOption {
          type = lib.types.enum [
            "background"
            "bottom"
            "top"
            "overlay"
          ];
          default = "overlay";
          example = "bottom";
          description = desc "Wayland layer-shell layer for the watermark.";
        };
      };
    apply =
      let
        cfg = config.liuxu.home.gui.activate-linux;
      in
      {
        home.packages = [ pkgs.activate-linux-watermark ];
        liuxu.home.gui.wm.autostart = [
          [
            (lib.getExe pkgs.activate-linux-watermark)
            "--title"
            cfg.title
            "--build"
            cfg.build
            "--notice"
            cfg.notice
            "--text-scale"
            (toString config.liuxu.home.gui.a11y.textScale)
            "--layer"
            cfg.layer
          ]
        ];
      };
  };
}
