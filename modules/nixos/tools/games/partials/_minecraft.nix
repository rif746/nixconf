{
  cfg,
  inputs,
  systems,
}:
{
  options,
  lib,
  pkgs,
  ...
}:
let
  hasHomeManager = options ? home-manager;
in
{
  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      (lib.optionalAttrs hasHomeManager {
        home-manager.sharedModules = [
          {
            programs.prismlauncher = {
              enable = true;
              package = inputs.freesmlauncher.packages.${systems}.freesmlauncher;
            };
          }
        ];
      })
      (lib.mkIf (!hasHomeManager) {
        environment.systemPackages = [ inputs.freesmlauncher.packages.${systems}.freesmlauncher ];
      })
    ]
  );
}
