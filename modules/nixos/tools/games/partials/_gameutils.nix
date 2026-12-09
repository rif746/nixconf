{ cfg }:
{
  lib,
  pkgs,
  ...
}:
{
  config = lib.mkIf cfg.enable {
    programs.gamemode.enable = true;

    environment.systemPackages = with pkgs; [
      mangohud
      protonup-qt
    ];
  };
}
