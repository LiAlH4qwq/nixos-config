# Luciole, a native Wayland file manager from noctalia-dev.
# Source: https://github.com/noctalia-dev/luciole
{ lib, pkgs, ... }:
{
  here = {
    switch = {
      generate = true;
      default = true;
      premise = [ "gui" ];
    };
    apply = {
      # `nixos-26.11` does not package luciole yet, so use the unstable build
      # until the system upgrades to 27.05, then replace this tempFix with
      # the stable package.
      home.packages = [
        (lib.liuxu.tempFix "26.11" pkgs.unstable.luciole)
      ];
    };
  };
}
