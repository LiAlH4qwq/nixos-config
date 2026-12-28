{
  config,
  lib,
  pkgs,
  ...
}:
{
  here = {
    switch.generate = true;
    options.settings =
      let
        desc = lib.liuxu.mkHomeDesc;
      in
      lib.mkOption {
        type = lib.types.lines;
        default = "";
        example = lib.kdl.formats.v1 (with lib.kdl.extras.niri; [ (input [ disable-power-key-handling ]) ]);
        description = desc ''
          Extra niri settings in KDL, included after tessera's generated config.
        '';
      };
    apply = {
      tessera.niri.enable = true;
      tessera.settings = {
        appearance.prefer_no_csd = true;
        hotkey_overlay.skip_at_startup = true;
        layout.empty-workspace-above-first = true;
        overview.backdrop-color = "#faf4ed";
        input = {
          disable-power-key-handling = true;
          touchpad = {
            tap = true;
            natural_scroll = true;
          };
        };
      };
      tessera.niri.includes =
        let
          niri = lib.kdl.extras.niri;
          writeKdl = name: nodes: toString (pkgs.writeText name (lib.kdl.formats.v1 nodes));
        in
        [
          {
            optional = false;
            source = writeKdl "niri-xwayland-satellite.kdl" [
              (niri.xwayland-satellite [
                (niri.path "${pkgs.xwayland-satellite}/bin/xwayland-satellite")
              ])
            ];
          }
          {
            optional = false;
            source = writeKdl "niri-resize-keybinds.kdl" [
              (niri.binds [
                (niri.n "Mod+Equal" [ (niri.set-column-width "+5%") ])
                (niri.n "Mod+Minus" [ (niri.set-column-width "-5%") ])
              ])
            ];
          }
          {
            optional = true;
            source = "~/.config/niri/disable-dwt-in-hsr.kdl";
          }
        ]
        ++ lib.optional (config.liuxu.home.gui.niri.settings != "") {
          optional = false;
          source = toString (pkgs.writeText "niri-extra-settings.kdl" config.liuxu.home.gui.niri.settings);
        };
    };
  };
}
