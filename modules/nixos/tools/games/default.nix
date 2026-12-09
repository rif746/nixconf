{ inputs, ... }:
{
  flake.nixosModules.tools-gaming =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.nixos.tools.gaming;
    in
    {
      imports = [
        (import ./partials/_gameutils.nix { cfg = cfg.gameutils; })
        (import ./partials/_steam.nix { cfg = cfg.steam; })
        (import ./partials/_lutris.nix { cfg = cfg.lutris; })
        (import ./partials/_epic.nix { cfg = cfg.epic; })
        (import ./partials/_minecraft.nix {
          cfg = cfg.minecraft;
          systems = pkgs.stdenv.hostPlatform.system;
          inherit inputs;
        })
      ];

      options.nixos.tools.gaming = {
        gameutils.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Enable shared gaming utilities (MangoHud, ProtonUp-Qt)";
        };

        steam = {
          enable = lib.mkEnableOption "Steam client and system-level integrations";

          autoStart = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Start Steam silently in the background on graphical login";
          };
        };

        lutris.enable = lib.mkEnableOption "Lutris game manager with Proton-GE";

        epic.enable = lib.mkEnableOption "Epic Games / GOG / Amazon launcher via Heroic";

        minecraft.enable = lib.mkEnableOption "Minecraft launcher via Prism Launcher";
      };
    };
}
