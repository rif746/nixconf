{ inputs, ... }: {
  flake.nixosModules.tools-warp =
    {
      config,
      lib,
      pkgs,
      user,
      ...
    }:
    let
      cfg = config.nixos.tools.cloudflare-warp;
    in
    {
      options.nixos.tools.cloudflare-warp = {
        enable = lib.mkEnableOption "Activate Cloudflare WARP+ connection";
      };

      config = lib.mkIf cfg.enable {
        services.cloudflare-warp = {
          enable = true;
        };
      };
    };
}
