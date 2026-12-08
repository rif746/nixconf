{ ... }:
{
  flake.nixosModules.services-tailscale =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.nixos.services.tailscale;
    in
    {
      options.nixos.services.tailscale = {
        enable = lib.mkEnableOption "Tailscale mesh VPN service";

        exitNode.enable = lib.mkEnableOption "Advertise this host as a Tailscale VPN exit node";
      };

      config = lib.mkIf cfg.enable {
        environment.systemPackages = [ pkgs.tailscale ];

        services.tailscale = {
          enable = true;
          useRoutingFeatures = if cfg.exitNode.enable then "both" else "client";
        };

        networking.firewall = {
          checkReversePath = "loose";
          trustedInterfaces = [ "tailscale0" ];
        };
      };
    };
}
