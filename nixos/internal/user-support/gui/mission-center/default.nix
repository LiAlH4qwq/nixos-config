{
  lib,
  pkgs,
  ...
}:
{
  here = {
    switch = {
      generate = true;
      default = true;
      premise = {
        scope = "home";
        path = [
          "gui"
        ];
      };
    };

    apply = {
      # Mission Center launches nethogs for per-process network usage.
      security.wrappers.nethogs = {
        owner = "root";
        group = "root";
        capabilities = "cap_net_admin,cap_net_raw,cap_dac_read_search,cap_sys_ptrace+ep";
        source = lib.getExe pkgs.nethogs;
      };

      # Mission Center reads CPU power draw from the powercap energy counters.
      services.udev.extraRules = ''
        SUBSYSTEM=="powercap", KERNEL=="intel-rapl*", RUN+="${lib.getExe' pkgs.coreutils "chmod"} a+r /sys/%p/energy_uj"
      '';

      # Equivalent of sensors-detect's standard CPU temperature probe.
      # Board-specific Super I/O fan drivers belong in the device layer.
      boot.kernelModules = [ "coretemp" ];
    };
  };
}
