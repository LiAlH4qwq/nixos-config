{
  config,
  inputs,
  lib,
  pkgs,
  root,
  ...
}:
{
  imports = [ inputs.noctalia-greeter.nixosModules.default ];

  here = {
    switch =
      let
        desc = lib.liuxu.mkOsDesc;
      in
      {
        generate = true;
        default = config.liuxu.nixos.internal.final.internal.user-support.gui.enable;
        description = desc ''
          Whether to enable Display Manager.
            Won't be actually enabled if no user has GUI enabled.
        '';
      };

    apply = lib.mkIf config.liuxu.nixos.internal.user-support.gui.display-manager.enable (
      lib.liuxu.mkIfElse config.liuxu.nixos.internal.final.internal.user-support.gui.enable
        {
          services.displayManager.noctalia-greeter = {
            enable = true;
            settings = {
              appearance = {
                # Builtin schemes always render their dark palette, so expose
                # Rosé Pine Dawn as a complete declarative palette.
                scheme = "Synced";
                theme_mode = "light";
                palette = {
                  primary = "#d7827e";
                  on_primary = "#faf4ed";
                  secondary = "#56949f";
                  on_secondary = "#faf4ed";
                  tertiary = "#286983";
                  on_tertiary = "#faf4ed";
                  error = "#b4637a";
                  on_error = "#faf4ed";
                  surface = "#fffaf3";
                  on_surface = "#575279";
                  surface_variant = "#f2e9e1";
                  on_surface_variant = "#797593";
                  outline = "#dfdad9";
                  shadow = "#faf4ed";
                  hover = "#cecacd";
                  on_hover = "#575279";
                };
                wallpaper = {
                  path = "${root}/assets/rainy-everything-in-the-night.png";
                  fill_mode = "crop";
                };
              };
              cursor = {
                theme = "BreezeX-RosePineDawn-Linux";
                path = pkgs.rose-pine-cursor;
              };
            };
          };
          # The declarative greeter.toml lives in the store and is symlinked
          # into place by the module on every activation. Only sync.toml is
          # real state (last session/scheme), but the greeter rewrites it with
          # an atomic rename, which cannot replace a bind-mounted file, so the
          # state directory itself has to be preserved.
          preservation.preserveAt.persist.directories = lib.singleton {
            directory = "/var/lib/noctalia-greeter";
            user = "greeter";
          };
        }
        {
          warnings = lib.singleton ''
            Liuxu: Display Manager is enabled,
              which is for logining to GUI easilier,
              but no user has enabled GUI,
              Display Manager won't have any effect,
              so it won't be actually enabled.
          '';
        }
    );
  };
}
