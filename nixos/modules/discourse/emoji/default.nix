{
  config,
  lib,
  pkgs,
  ...
}:
{
  here = {
    switch = {
      generate = true;
      default = false;
      premise = [ "discourse" ];
    };
    options =
      let
        desc = lib.liuxu.mkOsDesc;
      in
      {
        groups = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                label = lib.mkOption {
                  type = lib.types.nullOr lib.types.singleLineStr;
                  default = null;
                  description = desc ''
                    Label of the emoji picker group collecting these emoji.
                    `null` uses the attribute name of the group.
                  '';
                };
                source = lib.mkOption {
                  type = lib.types.path;
                  description = desc ''
                    Directory of emoji images.
                    Every image in it becomes the custom emoji `<group>_<stem>`,
                    where `<stem>` is the file name without its extension.
                  '';
                };
              };
            }
          );
          default = { };
          description = desc ''
            Custom emoji groups imported into Discourse at start-up.
            The declared set is reconciled on every start: missing emoji are
            uploaded, changed images are replaced, and emoji that are no longer
            declared are removed.  Disabling the module leaves the imported
            emoji in place.
          '';
        };
      };
    apply =
      let
        cfg = config.liuxu.nixos.discourse.emoji;
        groups = lib.mapAttrsToList (slug: group: {
          label = if group.label == null then slug else group.label;
          emojis =
            let
              # A dedicated store path per group keeps the manifest stable while
              # unrelated parts of this flake's source tree change, so the
              # service only restarts when the emoji themselves do.
              store = builtins.path {
                path = group.source;
                name = "discourse-liuxu-emoji-${slug}";
              };
            in
            map (file: {
              name = "${slug}_${builtins.head (builtins.split "\\.[^.]*$" (baseNameOf file))}";
              file = toString file;
            }) (lib.filesystem.listFilesRecursive store);
        }) cfg.groups;
        names = lib.concatMap (group: map (emoji: emoji.name) group.emojis) groups;
        manifest = pkgs.writeText "discourse-liuxu-emoji.json" (builtins.toJSON { inherit groups; });
      in
      {
        assertions = [
          {
            assertion = names == lib.unique names;
            message = "liuxu.nixos.discourse.emoji: custom emoji names must be unique across all groups";
          }
          {
            assertion = lib.all (name: builtins.match "[a-z0-9][a-z0-9_+-]*" name != null) names;
            message = "liuxu.nixos.discourse.emoji: custom emoji names must match [a-z0-9][a-z0-9_+-]*";
          }
        ];
        systemd.services.discourse = {
          environment.LIUXU_EMOJI_MANIFEST = toString manifest;
          restartTriggers = [ manifest ];
        };
      };
  };
}
