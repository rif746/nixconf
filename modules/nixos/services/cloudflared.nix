{ ... }:
{
  flake.nixosModules.services-cloudflared =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.nixos.services.cloudflared;
      credentialsFiles = lib.unique (lib.mapAttrsToList (_: tunnel: tunnel.credentialsFile) cfg.tunnels);
    in
    {
      options.nixos.services.cloudflared = {
        enable = lib.mkEnableOption "Cloudflare Zero Trust Tunnel (cloudflared)";

        package = lib.mkPackageOption pkgs "cloudflared" { };

        tunnels = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                credentialsFile = lib.mkOption {
                  type = lib.types.str;
                  default = "/etc/secrets/cloudflared-tunnel.json";
                  description = "Path to the tunnel credentials JSON file";
                };
                warpRouting = {
                  enable = lib.mkEnableOption "WARP routing for private network access (Termius/SSH via LAN IP)";
                };
                default = lib.mkOption {
                  type = lib.types.str;
                  default = "http_status:404";
                  description = "Default fallback ingress service";
                };
                ingress = lib.mkOption {
                  type = lib.types.attrsOf (
                    lib.types.either lib.types.str (
                      lib.types.submodule {
                        options = {
                          service = lib.mkOption {
                            type = lib.types.str;
                            description = "Target local service URL";
                          };
                          originRequest = lib.mkOption {
                            type = lib.types.attrsOf lib.types.anything;
                            default = { };
                            description = "Per-ingress origin request settings";
                          };
                        };
                      }
                    )
                  );
                  default = { };
                  description = "Mapping of public hostnames to local services";
                };
              };
            }
          );
          default = { };
          description = "Declarative locally-managed Cloudflare tunnels";
        };
      };

      config = lib.mkIf cfg.enable {
        environment.systemPackages = [ cfg.package ];

        services.cloudflared = {
          enable = true;
          inherit (cfg) package;
          tunnels = lib.mapAttrs (_: tunnel: {
            inherit (tunnel) credentialsFile default ingress;
            warp-routing.enabled = tunnel.warpRouting.enable;
          }) cfg.tunnels;
        };

        systemd.tmpfiles.rules = [
          "d /etc/secrets 0700 root root -"
        ]
        ++ map (file: "z ${file} 0600 root root -") credentialsFiles;
      };
    };
}
