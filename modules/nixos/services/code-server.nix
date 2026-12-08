{ ... }:
{
  flake.nixosModules.services-code-server =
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
      cfg = config.nixos.services.code-server;
      internalPort = cfg.port + 10000;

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
      options.nixos.services.code-server = {
        enable = lib.mkEnableOption "Browser-based VS Code server (code-server)";

        onDemand = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Start code-server only when a client connects via systemd socket activation and stop it when idle.";
        };

        idleTimeout = lib.mkOption {
          type = lib.types.str;
          default = "5m";
          description = "Idle duration after all browser tabs close before stopping code-server.";
        };

        package = lib.mkPackageOption pkgs "code-server" { };

        user = lib.mkOption {
          type = lib.types.str;
          default = user.name;
          description = "User account running code-server.";
        };

        group = lib.mkOption {
          type = lib.types.str;
          default = "users";
          description = "Primary group running code-server.";
        };

        host = lib.mkOption {
          type = lib.types.str;
          default = "127.0.0.1";
          description = "Listen address for code-server.";
        };

        port = lib.mkOption {
          type = lib.types.port;
          default = 8080;
          description = "Local TCP port exposed for code-server.";
        };

        auth = lib.mkOption {
          type = lib.types.enum [
            "password"
            "none"
          ];
          default = "password";
          description = "Authentication mode (use 'none' only if protected by Cloudflare Access).";
        };

        hashedPassword = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Argon2 hashed password (if null, code-server auto-generates one in ~/.config/code-server/config.yaml).";
        };

        extraPackages = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = with pkgs; [
            git
            ripgrep
            fd
            curl
          ];
          description = "Additional packages exposed in the code-server integrated terminal PATH.";
        };

        extensions = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = [ ];
          description = "Declarative VS Code extensions from pkgs.vscode-extensions.";
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = !cfg.onDemand || cfg.port <= 55535;
            message = "nixos.services.code-server: port must be <= 55535 when onDemand is enabled.";
          }
        ];

        services.code-server = {
          enable = true;
          package = finalPackage;
          inherit (cfg)
            user
            group
            auth
            extraPackages
            ;
          host = if cfg.onDemand then "127.0.0.1" else cfg.host;
          port = if cfg.onDemand then internalPort else cfg.port;
          hashedPassword = lib.mkIf (cfg.hashedPassword != null) cfg.hashedPassword;
          disableTelemetry = true;
          disableUpdateCheck = true;
          disableWorkspaceTrust = true;
        };

        systemd.services.code-server = {
          path = [
            "/etc/profiles/per-user/${cfg.user}"
            "/run/current-system/sw"
          ];
          wantedBy = lib.mkIf cfg.onDemand (lib.mkForce [ ]);
          unitConfig = lib.mkIf cfg.onDemand {
            StopWhenUnneeded = true;
          };
          postStart = lib.mkIf cfg.onDemand ''
            for _ in $(seq 1 100); do
              if (echo >/dev/tcp/127.0.0.1/${toString internalPort}) 2>/dev/null; then
                exit 0
              fi
              sleep 0.1
            done
            echo "code-server failed to listen on 127.0.0.1:${toString internalPort}" >&2
            exit 1
          '';
        };

        systemd.sockets.code-server-proxy = lib.mkIf cfg.onDemand {
          description = "On-Demand Socket for code-server (${cfg.host}:${toString cfg.port})";
          wantedBy = [ "sockets.target" ];
          socketConfig = {
            ListenStream = "${cfg.host}:${toString cfg.port}";
            NoDelay = true;
          };
        };

        systemd.services.code-server-proxy = lib.mkIf cfg.onDemand {
          description = "On-Demand Socket Proxy for code-server";
          requires = [
            "code-server.service"
            "code-server-proxy.socket"
          ];
          after = [
            "code-server.service"
            "code-server-proxy.socket"
          ];
          serviceConfig = {
            ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd --exit-idle-time=${cfg.idleTimeout} 127.0.0.1:${toString internalPort}";
          };
        };
      };
    };
}
