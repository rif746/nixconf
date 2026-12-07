{ ... }:
{
  flake.nixosModules.services-vnc =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.nixos.services.vnc;

      xvncSessionScript = pkgs.writeShellScript "xvnc-virtual-session" ''
        set -euo pipefail

        PASSWD_FILE="$HOME/.config/vnc/passwd"
        if [ ! -f "$PASSWD_FILE" ]; then
          echo "VNC password file not found at $PASSWD_FILE. Run: vncpasswd $PASSWD_FILE" >&2
          exit 1
        fi

        # Remove stale display lock files left by an uncleanly terminated session
        rm -f "/tmp/.X${toString cfg.display}-lock" "/tmp/.X11-unix/X${toString cfg.display}"

        # Run a separate virtual X server bound exclusively to 127.0.0.1
        ${pkgs.tigervnc}/bin/Xvnc ":${toString cfg.display}" \
          -rfbport "${toString cfg.port}" \
          -localhost yes \
          -SecurityTypes VncAuth \
          -PasswordFile "$PASSWD_FILE" \
          -geometry "${cfg.resolution}" \
          -depth 24 \
          -AlwaysShared &
        XVNC_PID=$!
        trap "kill $XVNC_PID 2>/dev/null || true" EXIT

        # Wait for the virtual X11 socket to become available
        for _ in $(seq 1 30); do
          [ -S "/tmp/.X11-unix/X${toString cfg.display}" ] && break
          sleep 0.2
        done

        # Isolate the Cinnamon X11 session from the physical desktop (:0)
        export DISPLAY=":${toString cfg.display}"
        export XDG_SESSION_TYPE="x11"
        export XDG_CURRENT_DESKTOP="X-Cinnamon"
        export DESKTOP_SESSION="cinnamon"
        unset WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS

        ${pkgs.xorg.xsetroot}/bin/xsetroot -solid "#1e1e2e"
        exec ${pkgs.dbus}/bin/dbus-run-session -- ${cfg.sessionCommand}
      '';
    in
    {
      options.nixos.services.vnc = {
        enable = lib.mkEnableOption "Localhost-bound virtual desktop VNC server";

        backend = lib.mkOption {
          type = lib.types.enum [
            "xvnc"
            "wayvnc"
          ];
          default = "xvnc";
          description = "VNC server backend (xvnc for X11 virtual display, wayvnc reserved for future headless Wayland).";
        };

        user = lib.mkOption {
          type = lib.types.str;
          default = "syarif";
          description = "User account running the virtual VNC desktop.";
        };

        display = lib.mkOption {
          type = lib.types.int;
          default = 1;
          description = "Virtual X display number for Xvnc (e.g., 1 for :1, separate from physical :0).";
        };

        port = lib.mkOption {
          type = lib.types.port;
          default = 5900;
          description = "Localhost TCP port for VNC connections.";
        };

        resolution = lib.mkOption {
          type = lib.types.str;
          default = "1920x1080";
          description = "Virtual screen resolution (WIDTHxHEIGHT).";
        };

        sessionCommand = lib.mkOption {
          type = lib.types.str;
          default = "cinnamon-session";
          description = "Desktop session or window manager command launched inside Xvnc.";
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = cfg.backend == "xvnc";
            message = "nixos.services.vnc.backend = \"wayvnc\" is not implemented yet; use \"xvnc\" for now.";
          }
        ];

        environment.systemPackages = with pkgs; [
          tigervnc
          xorg.xsetroot
        ];

        # Run the user service in the background without requiring a physical login
        users.users.${cfg.user}.linger = true;

        systemd.user.services.vnc-virtual = lib.mkIf (cfg.backend == "xvnc") {
          description = "TigerVNC Isolated Virtual Desktop (:${toString cfg.display})";
          after = [ "network.target" ];
          wantedBy = [ "default.target" ];
          path = [
            "/run/current-system/sw"
            "/etc/profiles/per-user/${cfg.user}"
          ];
          serviceConfig = {
            ExecStart = "${xvncSessionScript}";
            Restart = "on-failure";
            RestartSec = 3;
          };
        };
      };
    };
}
