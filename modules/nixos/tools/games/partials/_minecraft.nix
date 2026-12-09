{ cfg }:
{
  options,
  lib,
  pkgs,
  freesmlauncher,
  system,
  ...
}:
let
  hasHomeManager = options ? home-manager;
  prismPkg = freesmlauncher.packages.${system}.freesmlauncher.override {
    jdks = with pkgs; [
      jdk21
      jdk17
      jdk8
    ];
  };
in
{
  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      (lib.optionalAttrs hasHomeManager {
        home-manager.sharedModules = [
          {
            programs.prismlauncher = {
              enable = true;
              package = prismPkg;
            };
          }
        ];
      })
      (lib.mkIf (!hasHomeManager) {
        environment.systemPackages = [ prismPkg ];
      })
    ]
  );
}
