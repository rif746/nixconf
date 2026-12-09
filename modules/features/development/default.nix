{ ... }: {
  flake.homeModules.devkit =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.features.development;
    in
    {
      imports = [
        (import ./partials/_godot.nix { cfg = cfg.godot; })
        (import ./partials/_jetbrains.nix { cfg = cfg.jetbrains; })
        (import ./partials/_vscode.nix { cfg = cfg.vscode; })
      ];

      options.features.development = {
        godot = {
          enable = lib.mkEnableOption "Godot Engine for Game Creation";

          mono.enable = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Godot Mono for C# Support";
          };
        };
        vscode = {
          enable = lib.mkEnableOption "Visual Studio Code for writing code";
        };
        jetbrains = {
          android-studio.enable = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Android Studio IDE";
          };
          phpstorm.enable = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "JetBrains PhpStorm IDE";
          };
          goland.enable = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "JetBrains GoLand IDE";
          };
          datagrip.enable = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "JetBrains DataGrip Database IDE";
          };
          pycharm.enable = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "JetBrains PyCharm Professional IDE";
          };
        };
      };
    };
}
