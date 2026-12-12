{
  inputs,
  lib,
  ...
}:
{
  imports = [ inputs.zen.homeModules.beta ];

  here = {
    switch = {
      generate = true;
      default = true;
      premise = [ "gui" ];
    };
    apply = {
      programs.zen-browser = {
        enable = true;
        profiles.default = {
          pinsForce = true;
          pinsForceAction = "remove";
          pins.netease-cloud-music = {
            title = "Netease Cloud Music";
            isEssential = true;
            url = "https://music.163.com/st/webplayer";
          };
        };
      };
      liuxu.home.preservation.directories = [ ".config/zen/default" ];
    };
  };
}
