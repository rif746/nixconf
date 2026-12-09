{ cfg }:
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
            programs.lutris = {
              enable = true;
              defaultWinePackage = pkgs.proton-ge-bin;
            };
          }
        ];
      })
      (lib.mkIf (!hasHomeManager) {
        environment.systemPackages = with pkgs; [
          lutris
          proton-ge-bin
        ];
      })
    ]
  );
}
