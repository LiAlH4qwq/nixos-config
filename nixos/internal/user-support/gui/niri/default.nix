{ lib, ... }:
{
  here = {
    switch = {
      generate = true;
      default = true;
      premise = {
        scope = "home";
        path = [
          "gui"
          "niri"
        ];
      };
    };
    apply = {
      programs.niri.enable = true;
      # The nixpkgs niri module hard-codes gnome-keyring as the Secret portal
      # implementation. oo7 replaces gnome-keyring here, and its `.portal` file
      # is `UseIn=gnome`, so a niri session has to name it explicitly.
      xdg.portal.config.niri."org.freedesktop.impl.portal.Secret" = lib.mkForce "oo7-portal";
    };
  };
}
