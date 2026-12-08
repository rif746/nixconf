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

      ingressSubmodule = lib.types.submodule {
        options = {
          service = lib.mkOption {
            type = lib.types.str;
            description = "Target local service URL (e.g. ssh://localhost:22 or http://127.0.0.1:80).";
          };

          originRequest = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = { };
            description = "Per-ingress origin request settings passed to cloudflared.";
          };
        };
      };

      tunnelSubmodule = lib.types.submodule {
        options = {
          credentialsFile = lib.mkOption {
            type = lib.types.str;
            default = "/etc/secrets/cloudflared-tunnel.json";
            description = "Runtime path to the tunnel credentials JSON file (outside /nix/store).";
          };

          warpRouting.enable = lib.mkEnableOption "WARP private network routing for this tunnel";

          default = lib.mkOption {
            type = lib.types.str;
            default = "http_status:404";
            description = "Default fallback ingress service when no hostname matches.";
          };

          ingress = lib.mkOption {
            type = lib.types.attrsOf (lib.types.either lib.types.str ingressSubmodule);
            default = { };
            description = "Mapping of public hostnames to local services.";
          };
        };
      };

      normalizeIngress =
        entry:
        if builtins.isString entry then
          entry
        else
          {
            inherit (entry) service;
          }
          // lib.optionalAttrs (entry.originRequest != { }) {
            inherit (entry) originRequest;
          };

      mkTunnelConfig =
        _: tunnel:
        {
          inherit (tunnel) credentialsFile default;
          ingress = lib.mapAttrs (_: normalizeIngress) tunnel.ingress;
        }
        // lib.optionalAttrs tunnel.warpRouting.enable {
          warp-routing.enabled = true;
        };

      credentialsFiles = lib.unique (lib.mapAttrsToList (_: tunnel: tunnel.credentialsFile) cfg.tunnels);
    in
    {
      options.nixos.services.cloudflared = {
        enable = lib.mkEnableOption "Cloudflare Zero Trust Tunnel (cloudflared)";

        package = lib.mkPackageOption pkgs "cloudflared" { };

        tunnels = lib.mkOption {
          type = lib.types.attrsOf tunnelSubmodule;
          default = { };
          description = "Declarative locally-managed Cloudflare tunnels.";
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = lib.all (file: !(lib.hasPrefix "/nix/store" file)) credentialsFiles;
            message = "nixos.services.cloudflared: credentialsFile must be a runtime path (e.g. /etc/secrets/...), not a /nix/store path.";
          }
        ];

        environment.systemPackages = [ cfg.package ];

        services.cloudflared = {
          enable = true;
          inherit (cfg) package;
          tunnels = lib.mapAttrs mkTunnelConfig cfg.tunnels;
        };

        systemd.tmpfiles.rules = lib.optionals (credentialsFiles != [ ]) (
          [ "d /etc/secrets 0700 root root -" ] ++ map (file: "z ${file} 0600 root root -") credentialsFiles
        );
      };
    };
}
