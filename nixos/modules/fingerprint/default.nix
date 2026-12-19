{ config, lib, ... }:
{
  here = {
    switch.generate = true;
    apply = {
      services.fprintd = {
        enable = true;
      };
      # Make enrolled fingerprints persistent.
      preservation.preserveAt.persist.directories = [ "/var/lib/fprint" ];
      # Why default settings enable fprint auth for it?
      # Noctalia's lock screen drives fprintd itself over D-Bus. Leaving
      # pam_fprintd in the shared `login` PAM service makes password/PIN
      # unlocks wait on the sensor and hit Noctalia's 30s helper timeout.
      # Greetd still authenticates through PAM, so keep fingerprint login by
      # putting the module back in front of its `login` substack (after
      # libpam-pwdfile-rs's PIN rule, matching the old stack order).
      security.pam.services = lib.mkMerge [
        {
          sshd.fprintAuth = false;
          login.fprintAuth = false;
        }
        (lib.mkIf (config.services.greetd.enable && config.security.shadow.enable) {
          greetd.rules.auth.fprintd = {
            control = "sufficient";
            modulePath = "${config.services.fprintd.package}/lib/security/pam_fprintd.so";
            order = config.security.pam.services.greetd.rules.auth.login.order - 50;
          };
        })
      ];
    };
  };
}
