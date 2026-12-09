{ cfg }:
{
  config,
  lib,
  pkgs,
  ...
}:
{
  config = {
    home.packages =
      with pkgs;
      (lib.optional cfg.android-studio.enable android-studio)
      ++ (lib.optional cfg.phpstorm.enable phpstorm)
      ++ (lib.optional cfg.goland.enable goland)
      ++ (lib.optional cfg.datagrip.enable datagrip)
      ++ (lib.optional cfg.pycharm.enable pycharm-professional);
  };
}
