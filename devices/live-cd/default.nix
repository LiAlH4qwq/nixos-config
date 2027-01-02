{
  config,
  inputs,
  lib,
  pkgs,
  scopes,
  ...
}:
{
  imports = [
    (lib.nix-tree-modules.mkTree {
      inherit scopes;
      scopeName = "device";
      dir = ./users;
      base = [ "users" ];
    })
    inputs.pe-key-scanner.nixosModules.default
    "${inputs.nixpkgs}/nixos/modules/installer/cd-dvd/iso-image.nix"
  ];

  liuxu = {
    nixos = {
      bluetooth.enable = true;
      brightness.enable = true;
      laptop.enable = true;
      network.song-of-welkin-moon.enable = true;
      nix.github-access-token.enable = false;
      pin.enable = false;
      vaultix = {
        # A dedicated post-quantum age identity for the live environment lives
        # on removable media as LIUXUTOOLS/age.key.
        hostPubkey = ./vaultix-host.pub;
        hostKeys = [
          {
            path = "/run/pe-key-scanner/age.key";
            type = "age";
          }
        ];
      };
    };
    system.version-when-installed = config.system.nixos.release;
  };

  environment.systemPackages = with pkgs; [ cryptsetup ];

  isoImage = {
    makeEfiBootable = true;
    makeUsbBootable = true;
  };

  services.pe-key-scanner = {
    enable = true;
    settings = {
      search_path = "LIUXUTOOLS/age.key";
      output = "/run/pe-key-scanner/age.key";
    };
    service.restartOnSuccess = [ "vaultix-activate.service" ];
  };

  preservation.enable = false;

  hardware.enableAllHardware = true;

  boot.kernelParams = [
    "systemd.log_level=debug"
    "systemd.log_target=console"
  ];
}
