{ pkgs, ... }:
{
  here = {
    switch.generate = true;
    apply = {
      programs.virt-manager.enable = true;
      virtualisation = {
        spiceUSBRedirection.enable = true;
        libvirtd = {
          enable = true;
          qemu = {
            package = pkgs.qemu_kvm;
            vhostUserPackages = with pkgs; [ virtiofsd ];
          };
        };
      };
      systemd.tmpfiles.settings.sr-iov."/sys/devices/pci0000:00/0000:00:02.0/sriov_numvfs".w.argument =
        "1";
      boot.kernelParams = [
        "intel_iommu=on"
        "xe.max_vfs=1"
      ];
      preservation.preserveAt.persist.directories = [ "/var/lib/libvirt" ];

      # libvirtd has Wants=systemd-machined.service, so a client connecting
      # to libvirtd.socket while switch-to-configuration is restarting
      # systemd-machined can start the service directly and make the socket
      # unit fail with "Socket service systemd-machined.service already
      # active". Skip restarting it on switch; it picks up new unit files on
      # the next boot.
      systemd.services.systemd-machined.unitConfig.X-RestartIfChanged = false;
    };
  };
}
