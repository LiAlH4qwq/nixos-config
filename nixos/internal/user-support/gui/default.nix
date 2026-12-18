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
      default = true;
      premise = {
        any = [
          [
            "here"
            "niri"
          ]
          [
            "here"
            "umbriel"
          ]
        ];
      };
    };
    apply.programs = {
      # these programs can't simply be enabled only in the user scope.
      _1password.enable = true;
      _1password-gui = {
        enable = true;
        polkitPolicyOwners =
          config.home-manager.users
          |> lib.filterAttrs (_: cfg: cfg.liuxu.home.internal.final.gui.enable)
          |> lib.attrNames;
      };
    };

    apply.systemd = {
      # Input handling has to keep up under full CPU load. Both compositors
      # and fcitx5 run in session.slice, which gets priority over app.slice
      # (where builds and other CPU-heavy work live) and system.slice.
      slices.user.sliceConfig.CPUWeight = 10000;
      user.slices.session.sliceConfig.CPUWeight = 10000;
    };

    apply.services = {
      # The nixpkgs niri module defaults gnome-keyring on. Force it off: two
      # Secret Service providers cannot own `org.freedesktop.secrets` at once.
      gnome.gnome-keyring.enable = lib.mkForce false;
      gvfs.enable = true;
      # oo7 replaces gnome-keyring as the Secret Service provider. Unlocking
      # does not go through the display manager: the daemon reads its keyring
      # password from the `oo7.keyring-encryption-password` systemd credential
      # in `$XDG_CONFIG_HOME/credstore.encrypted/`. Create it once per host,
      # entering the keyring password (oo7 migrates gnome-keyring's keyrings
      # into `~/.local/share/keyrings/v1` only when that password still
      # matches; otherwise it starts a fresh collection):
      #
      #   mkdir -p ~/.config/credstore.encrypted
      #   systemd-ask-password --echo=no | tr -d '\n' |
      #     systemd-creds encrypt --user --name=oo7.keyring-encryption-password - \
      #       ~/.config/credstore.encrypted/oo7.keyring-encryption-password
      #
      # A newline would become part of the password, hence the `tr`.
      # User-scoped credentials are sealed with the host key plus TPM2 (no PCR
      # policy: bound to this TPM, this user and the machine-id), so
      # `/var/lib/systemd` is persisted by `nixos/persist`. The blob still
      # cannot be committed or shared between hosts: if the TPM is cleared or
      # the host key is lost, re-run the command with the keyring password.
      oo7.enable = true;
      pipewire = {
        enable = true;
        socketActivation = true;
        audio.enable = true;
        pulse.enable = true;
        wireplumber.enable = true;
        alsa = {
          enable = true;
        };
      };
    };
    apply.environment.systemPackages = with pkgs; [ bitwarden-desktop ];
  };
}
