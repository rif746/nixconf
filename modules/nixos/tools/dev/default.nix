{ ... }:
{
  flake.nixosModules.tools-devkit =
    {
      user,
      config,
      lib,
      ...
    }:
    let
      cfg = config.nixos.tools.devkit;
    in
    {
      imports = [
        (import ./partials/_android.nix { inherit cfg user; })
        (import ./partials/_cpp.nix { inherit cfg; })
        (import ./partials/_golang.nix { inherit user cfg; })
        (import ./partials/_rust.nix { inherit user cfg; })
        (import ./partials/_python.nix { inherit cfg; })
      ];

      options.nixos.tools.devkit = {
        android = {
          adb.enable = lib.mkEnableOption "ADB and fastboot USB debugging tools";
          sdk.enable = lib.mkEnableOption "Android SDK, JDK 17, and command-line build tools";
          flutter.enable = lib.mkEnableOption "Flutter SDK and full Android development environment";
        };
        cpp.enable = lib.mkEnableOption "C/C++ Development Environment";
        golang.enable = lib.mkEnableOption "Go Development Environment";
        rust.enable = lib.mkEnableOption "Rust Development Environment";
        python.enable = lib.mkEnableOption "Python Development Environment";
      };
    };
}
