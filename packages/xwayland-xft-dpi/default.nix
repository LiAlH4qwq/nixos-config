{
  writers,
  pkgs,
  lib,
  xrdb,
  textScale ? 1.0,
}:
writers.writeNuBin "xwayland-xft-dpi" (
  pkgs.replaceVars ./xwayland-xft-dpi.nu {
    xrdb = lib.getExe xrdb;
    textScale = toString (textScale * 1.0);
  }
)
