{ ... }: {
  flake.homeModules.apps-communication =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.features.apps.communication;
    in
    {
      options.features.apps.communication = {
        enable = lib.mkEnableOption "Communication application suite";

        ferdium.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Ferdium multi-service messaging app";
        };
        discord.enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Discord Client";
        };
      };

      config = lib.mkIf cfg.enable {
        home.packages =
          with pkgs;
          (lib.optional cfg.ferdium.enable ferdium) ++ (lib.optional cfg.discord.enable discord);

        xdg.configFile = lib.mkMerge [
          (lib.mkIf cfg.ferdium.enable {
            "autostart/ferdium.desktop".source = "${pkgs.ferdium}/share/applications/ferdium.desktop";
          })
          (lib.mkIf cfg.discord.enable {
            "autostart/discord.desktop".source = "${pkgs.discord}/share/applications/discord.desktop";
          })
        ];
      };
    };
}
