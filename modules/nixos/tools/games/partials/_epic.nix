{ cfg }:
{
  lib,
  pkgs,
  ...
}:
{
  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      pkgs.heroic
    ];
  };
}
