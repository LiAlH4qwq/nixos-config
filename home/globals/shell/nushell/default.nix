{ pkgs, ... }: {
  here = { };
  programs.nushell = {
    enable = true;
    # home.stateVersion is 25.11, where Home Manager still defaults this to
    # false. Without it env.nu never sources hm-session-vars.sh, so variables
    # such as SSH_AUTH_SOCK and STARSHIP_CONFIG are missing from nushell.
    loadSessionVariables = true;
    settings.show_banner = false;
    extraConfig = ''
      source ${./completion-menu.nu}
      source ${./fish-completer.nu}
    '';
  };

  home.packages = with pkgs; [ nufmt ];

  liuxu.home.preservation.files = [ ".config/nushell/history.txt" ];
}
