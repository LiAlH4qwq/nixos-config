# Crychic, a Matrix client.
# Source: https://github.com/crychic-dev/crychic
{ inputs, pkgs, ... }:
{
  here = {
    switch = {
      generate = true;
      default = true;
      premise = [ "gui" ];
    };
    apply = {
      home.packages = [ inputs.crychic.packages.${pkgs.stdenv.hostPlatform.system}.default ];

      # preferences.json is declared here rather than preserved: the app
      # writes it on nearly every interaction (window frame, last
      # homeserver, ...), so a read-only store link would be replaced at the
      # first save. force resets it to these values on each activation, and
      # session changes stay in the ephemeral home until then.
      xdg.configFile."crychic.moe/preferences.json" = {
        force = true;
        text = builtins.toJSON {
          color_scheme = "rose-pine";
          accent = "pink";
          last_homeserver = "https://matrix.lialh4.cyou";
          show_message_properties = true;
        };
      };

      # matrix.db, matrix.db-wal, secrets.id, pickle.key and
      # sliding_sync.json must stay together, and the app creates secrets.id
      # and pickle.key with link(2), which fails when a preserved file already
      # exists (an empty bindmount target or a dangling symlink). Persist the
      # directory as a whole instead of individual files. The app creates it
      # as 0700, so keep that instead of preservation's 0755 default.
      liuxu.home.preservation.directories = [
        {
          directory = ".local/share/crychic.moe";
          mode = "0700";
        }
      ];
    };
  };
}
