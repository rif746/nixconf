{ ... }:
{
  flake.nixosModules.services-openvscode-server =
    {
      config,
      lib,
      pkgs,
      user ? {
        name = "syarif";
      },
      ...
    }:
    let
      cfg = config.nixos.services.openvscode-server;
      internalPort = cfg.port + 10000;
      homeDir = config.users.users.${cfg.user}.home or "/home/${cfg.user}";
      defaultTokenFile = "${homeDir}/.config/openvscode-server/token";
      useAutoToken =
        !cfg.withoutConnectionToken && cfg.connectionToken == null && cfg.connectionTokenFile == null;

      finalPackage =
        if cfg.extensions == [ ] then
          cfg.package
        else
          pkgs.vscode-with-extensions.override {
            vscode = cfg.package;
            vscodeExtensions = cfg.extensions;
          };
    in
    {
      options.nixos.services.openvscode-server = {
        enable = lib.mkEnableOption "Browser-based OpenVSCode Server";

        onDemand = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Start openvscode-server only when a client connects via systemd socket activation and stop it when idle.";
        };

        idleTimeout = lib.mkOption {
          type = lib.types.str;
          default = "15m";
          description = "Idle duration after all browser tabs close before stopping openvscode-server.";
        };

        package = lib.mkPackageOption pkgs "openvscode-server" { };

        user = lib.mkOption {
          type = lib.types.str;
          default = user.name;
          description = "User account running openvscode-server.";
        };

        group = lib.mkOption {
          type = lib.types.str;
          default = "users";
          description = "Primary group running openvscode-server.";
        };

        host = lib.mkOption {
          type = lib.types.str;
          default = "127.0.0.1";
          description = "Listen address exposed by the proxy socket (or directly by openvscode-server when onDemand = false).";
        };

        port = lib.mkOption {
          type = lib.types.port;
          default = 8800;
          description = "Local TCP port exposed for openvscode-server (must be <= 55535 when onDemand = true).";
        };

        withoutConnectionToken = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Disable connection token check (enable only when gated behind Cloudflare Access).";
        };

        connectionToken = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Static connection token string (?tkn=<token>).";
        };

        connectionTokenFile = lib.mkOption {
          type = lib.types.nullOr lib.types.path;
          default = null;
          description = "Path to a file containing the connection token. When null and withoutConnectionToken is false, a persistent token is auto-generated in ~/.config/openvscode-server/token.";
        };

        extraPackages = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = with pkgs; [
            git
            ripgrep
            fd
            curl
          ];
          description = "Additional packages exposed in the integrated terminal PATH.";
        };

        extensions = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = [ ];
          description = "Declarative VS Code extensions from pkgs.vscode-extensions (Open VSX extensions can also be installed directly from the browser UI).";
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = !cfg.onDemand || cfg.port <= 55535;
            message = "nixos.services.openvscode-server: port must be <= 55535 when onDemand is enabled.";
          }
        ];

        services.openvscode-server = {
          enable = true;
          package = finalPackage;
          inherit (cfg)
            user
            group
            withoutConnectionToken
            connectionToken
            ;
          host = if cfg.onDemand then "127.0.0.1" else cfg.host;
          port = if cfg.onDemand then internalPort else cfg.port;
          connectionTokenFile = if useAutoToken then defaultTokenFile else cfg.connectionTokenFile;
          telemetryLevel = "off";
        };

        systemd.services.openvscode-server = {
          path = [
            "/etc/profiles/per-user/${cfg.user}"
            "/run/current-system/sw"
          ]
          ++ cfg.extraPackages;

          wantedBy = lib.mkIf cfg.onDemand (lib.mkForce [ ]);
          unitConfig = lib.mkIf cfg.onDemand {
            StopWhenUnneeded = true;
          };

          preStart = lib.mkIf useAutoToken ''
            if [ ! -s ${lib.escapeShellArg defaultTokenFile} ]; then
              mkdir -p ${lib.escapeShellArg (builtins.dirOf defaultTokenFile)}
              cat /proc/sys/kernel/random/uuid > ${lib.escapeShellArg defaultTokenFile}
              chmod 600 ${lib.escapeShellArg defaultTokenFile}
            fi
          '';

          postStart = lib.mkIf cfg.onDemand ''
            for _ in $(seq 1 100); do
              if (echo >/dev/tcp/127.0.0.1/${toString internalPort}) 2>/dev/null; then
                exit 0
              fi
              sleep 0.1
            done
            echo "openvscode-server failed to listen on 127.0.0.1:${toString internalPort}" >&2
            exit 1
          '';
        };

        systemd.sockets.openvscode-server-proxy = lib.mkIf cfg.onDemand {
          description = "On-Demand Socket for openvscode-server (${cfg.host}:${toString cfg.port})";
          wantedBy = [ "sockets.target" ];
          socketConfig = {
            ListenStream = "${cfg.host}:${toString cfg.port}";
            NoDelay = true;
          };
        };

        systemd.services.openvscode-server-proxy = lib.mkIf cfg.onDemand {
          description = "On-Demand Socket Proxy for openvscode-server";
          requires = [
            "openvscode-server.service"
            "openvscode-server-proxy.socket"
          ];
          after = [
            "openvscode-server.service"
            "openvscode-server-proxy.socket"
          ];
          serviceConfig = {
            ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd --exit-idle-time=${cfg.idleTimeout} 127.0.0.1:${toString internalPort}";
          };
        };
      };
    };
}
