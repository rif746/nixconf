{ ... }: {
  flake.homeModules.features-wine =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.features.apps.wine;
    in
    {
      options.features.apps.wine = {
        enable = lib.mkEnableOption "Run Windows Apps on Linux";
        wayland.enable = lib.mkEnableOption "Support for Wayland";
      };

      config = lib.mkIf cfg.enable {
        home.packages =
          with pkgs;
          [
            wineWow64Packages.stable
            winetricks
          ]
          ++ (lib.optional cfg.wayland.enable wineWow64Packages.waylandFull);
      };
    };
}
