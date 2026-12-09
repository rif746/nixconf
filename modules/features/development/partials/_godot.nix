{ cfg }:
{
  config,
  lib,
  pkgs,
  ...
}:
{
  config = lib.mkIf cfg.enable {
    home.packages =
      with pkgs;
      [
        godotPackages.godot
        blender
      ]
      ++ (lib.optional cfg.mono.enable godotPackages.godot-mono);
  };
}
