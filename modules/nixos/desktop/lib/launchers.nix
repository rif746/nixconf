# modules/nixos/desktop/default.nix
{ lib, ... }:
let
  mkLaunchers =
    {
      pkgs,
      userCfg,
      osCfg ? { },
    }:
    let
      godotVersion = lib.versions.majorMinor pkgs.godotPackages.godot.version;

      optionalLaunchers = [
        {
          cond =
            (userCfg.features.apps.browser.enable or false)
            && (userCfg.features.apps.browser.firefox.enable or false);
          desktop = "firefox.desktop";
        }
        {
          cond =
            (userCfg.features.apps.browser.enable or false)
            && (userCfg.features.apps.browser.brave.enable or false);
          desktop = "brave-browser.desktop";
        }
        {
          cond = userCfg.features.apps.communication.enable or false;
          desktop = "ferdium.desktop";
        }
        {
          cond = userCfg.features.development.jetbrains.android-studio.enable or false;
          desktop = "android-studio.desktop";
        }
        {
          cond = userCfg.features.development.jetbrains.phpstorm.enable or false;
          desktop = "phpstorm.desktop";
        }
        {
          cond = userCfg.features.development.jetbrains.datagrip.enable or false;
          desktop = "datagrip.desktop";
        }
        {
          cond = userCfg.features.development.jetbrains.pycharm.enable or false;
          desktop = "pycharm.desktop";
        }
        {
          cond = userCfg.features.development.jetbrains.goland.enable or false;
          desktop = "goland.desktop";
        }
        {
          cond = userCfg.features.development.godot.enable or false;
          desktop = "org.godotengine.Godot${godotVersion}.desktop";
        }
        {
          cond =
            (userCfg.features.development.godot.enable or false)
            && (userCfg.features.development.godot.mono.enable or false);
          desktop = "org.godotengine.GodotSharp${godotVersion}.desktop";
        }
        {
          cond = userCfg.features.development.vscode.enable or false;
          desktop = "codium.desktop";
        }
        {
          cond = osCfg.nixos.tools.gaming.steam.enable or false;
          desktop = "steam.desktop";
        }
      ];
    in
    map (x: x.desktop) (builtins.filter (x: x.cond) optionalLaunchers);
in
{
  flake.nixosModules.desktop-launchers =
    { config, pkgs, ... }:
    let
      hmUsers = lib.attrValues (config.home-manager.users or { });
    in
    {
      options.nixos.desktop.optionalLaunchers = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        readOnly = true;
        default = lib.unique (
          lib.concatMap (
            u:
            mkLaunchers {
              inherit pkgs;
              userCfg = u;
              osCfg = config;
            }
          ) hmUsers
        );
      };
    };

  flake.homeModules.desktop-launchers =
    {
      config,
      osConfig,
      pkgs,
      ...
    }:
    {
      options.features.desktop.optionalLaunchers = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        readOnly = true;
        default = mkLaunchers {
          inherit pkgs;
          userCfg = config;
          osCfg = osConfig;
        };
      };
    };
}
