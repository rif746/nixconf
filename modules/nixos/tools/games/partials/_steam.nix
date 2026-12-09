{ cfg }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  steamFonts = with pkgs; [
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
  ];
in
{
  config = lib.mkIf cfg.enable {
    programs.steam = {
      enable = true;
      remotePlay.openFirewall = true;
      dedicatedServer.openFirewall = true;
      localNetworkGameTransfers.openFirewall = true;
      protontricks.enable = true;
      gamescopeSession.enable = true;

      package = pkgs.steam.override {
        extraPkgs = _: steamFonts;
      };

      fontPackages = steamFonts;

      extraPackages = with pkgs; [ kdePackages.breeze ];
    };

    systemd.user.services.steam-autostart = lib.mkIf cfg.autoStart {
      description = "Start Steam automatically on login";
      wantedBy = [ "graphical-session.target" ];
      after = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      serviceConfig = {
        ExecStart = "${config.programs.steam.package}/bin/steam -silent";
        Restart = "on-failure";
      };
    };
  };
}
