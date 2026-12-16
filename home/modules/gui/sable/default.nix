# Sable Next, a Matrix client.
# Source: https://github.com/SableClient/sable-next
{ inputs, pkgs, ... }:
{
  here = {
    switch = {
      generate = true;
      default = true;
      premise = [ "gui" ];
    };
    apply = {
      home.packages = [
        (inputs.sable.packages.${pkgs.stdenv.hostPlatform.system}.sable-desktop.override {
          inherit (pkgs) sable-unwrapped;
        })
      ];

      # Electron keeps the login (localStorage/IndexedDB) and the desktop
      # settings in userData, and the native core keeps its database in the
      # XDG data home; both live under the stable build's app id.
      liuxu.home.preservation.directories = [
        {
          directory = ".config/moe.sable.client.electron";
          mode = "0700";
        }
        {
          directory = ".local/share/moe.sable.client";
          mode = "0700";
        }
      ];
    };
  };
}
