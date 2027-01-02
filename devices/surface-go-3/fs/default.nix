_: {
  # Partitions are addressed by GPT partition label so the installer only has
  # to create them with the names documented in the install guide:
  #   nixos-esp (FAT32), nixos-swap (LUKS), nixos-root (LUKS).
  boot.initrd.luks.devices = {
    root.device = "/dev/disk/by-partlabel/nixos-root";
    swap.device = "/dev/disk/by-partlabel/nixos-swap";
  };

  fileSystems = {
    "/" = {
      device = "tmpfs";
      fsType = "tmpfs";
      options = [
        "mode=755"
        "size=25%"
      ];
    };

    "/nix" = {
      device = "/dev/mapper/root";
      fsType = "btrfs";
      options = [
        "noatime"
        "compress=zstd"
        "subvol=@nix"
      ];
    };

    "/persist" = {
      device = "/dev/mapper/root";
      fsType = "btrfs";
      neededForBoot = true;
      options = [
        "noatime"
        "compress=zstd"
        "subvol=@persist"
      ];
    };

    "/var/log" = {
      device = "/dev/mapper/root";
      fsType = "btrfs";
      options = [
        "noatime"
        "compress=zstd"
        "subvol=@log"
      ];
    };

    "/boot" = {
      device = "/dev/disk/by-partlabel/nixos-esp";
      fsType = "vfat";
    };
  };

  swapDevices = [
    {
      device = "/dev/mapper/swap";
      options = [
        "discard"
      ];
    }
  ];

  boot.resumeDevice = "/dev/mapper/swap";
}
