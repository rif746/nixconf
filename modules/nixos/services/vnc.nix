{ ... }:
{
  flake.nixosModules.services-vnc =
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
      cfg = config.nixos.services.vnc;
      isXvnc = cfg.backend == "xvnc";

      xvncCommonFlags = lib.escapeShellArgs [
        "-SecurityTypes"
        "VncAuth"
        "-geometry"
        cfg.resolution
        "-depth"
        (toString cfg.depth)
      ];

      vncInnerSessionScript = pkgs.writeShellScript "vnc-inner-session" ''
        set -euo pipefail

        ${pkgs.xsetroot}/bin/xsetroot -solid "#1e1e2e" || true
        ${cfg.sessionCommand}
      '';

      commonPreStart = ''
        set -euo pipefail

        PASSWD_FILE="$HOME/.config/vnc/passwd"
        if [ ! -f "$PASSWD_FILE" ]; then
          echo "VNC password file not found at $PASSWD_FILE. Run: vncpasswd $PASSWD_FILE" >&2
          exit 1
        fi

        rm -f "/tmp/.X${toString cfg.display}-lock" "/tmp/.X11-unix/X${toString cfg.display}"
      '';

      launchSession = ''
        for _ in $(seq 1 50); do
          [ -S "/tmp/.X11-unix/X${toString cfg.display}" ] && break
          sleep 0.1
        done

        export DISPLAY=":${toString cfg.display}"
        export XDG_SESSION_TYPE="x11"
        export XDG_CURRENT_DESKTOP="X-Cinnamon"
        export DESKTOP_SESSION="cinnamon"
        unset WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS

        if ${pkgs.pulseaudio}/bin/pactl info >/dev/null 2>&1; then
          if ! ${pkgs.pulseaudio}/bin/pactl list short sinks | grep -q 'vnc_mute'; then
            ${pkgs.pulseaudio}/bin/pactl load-module module-null-sink \
              sink_name=vnc_mute \
              sink_properties=device.description="VNC_Muted_Output" >/dev/null || true
          fi
          export PULSE_SINK="vnc_mute"
          export PIPEWIRE_NODE="vnc_mute"
        fi

        exec ${pkgs.dbus}/bin/dbus-run-session -- ${vncInnerSessionScript}
      '';

      xvncInetdScript = pkgs.writeShellScript "xvnc-inetd-session" ''
        ${commonPreStart}

        SESSION_PID=""
        cleanup() {
          if [ -n "''${SESSION_PID:-}" ]; then
            pkill -TERM -P "$SESSION_PID" 2>/dev/null || true
            kill "$SESSION_PID" 2>/dev/null || true
          fi
        }
        trap cleanup EXIT INT TERM

        (
          ${launchSession}
        ) </dev/null >/dev/null &
        SESSION_PID=$!

        ${pkgs.tigervnc}/bin/Xvnc ":${toString cfg.display}" \
          -inetd \
          -PasswordFile "$PASSWD_FILE" \
          ${xvncCommonFlags} \
          -NeverShared
      '';

      xvncPersistentScript = pkgs.writeShellScript "xvnc-virtual-session" ''
        ${commonPreStart}

        XVNC_PID=""
        cleanup() {
          [ -n "''${XVNC_PID:-}" ] && kill "$XVNC_PID" 2>/dev/null || true
        }
        trap cleanup EXIT INT TERM

        ${pkgs.tigervnc}/bin/Xvnc ":${toString cfg.display}" \
          -rfbport "${toString cfg.port}" \
          -localhost yes \
          -PasswordFile "$PASSWD_FILE" \
          ${xvncCommonFlags} \
          -AlwaysShared &
        XVNC_PID=$!

        ${launchSession}
      '';

      clientTargetSubmodule = lib.types.submodule (
        { name, config, ... }:
        {
          options = {
            title = lib.mkOption {
              type = lib.types.str;
              default = "VNC (${name})";
              description = "Display name shown in the desktop shortcut and application launcher.";
            };

            comment = lib.mkOption {
              type = lib.types.str;
              default = "Remote desktop session to ${config.host}";
              description = "Tooltip description for the desktop entry.";
            };

            icon = lib.mkOption {
              type = lib.types.str;
              default = "preferences-desktop-remote-desktop";
              description = "Freedesktop icon name or absolute path to an icon file.";
            };

            desktopShortcut = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "Also symlink the .desktop shortcut into ~/Desktop.";
            };

            host = lib.mkOption {
              type = lib.types.str;
              description = "Target hostname or IP address reachable over VPN/LAN.";
            };

            user = lib.mkOption {
              type = lib.types.str;
              default = cfg.user;
              description = "SSH username on the target host.";
            };

            sshPort = lib.mkOption {
              type = lib.types.port;
              default = 22;
              description = "SSH port on the target host.";
            };

            identityFile = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Optional path to SSH private key.";
            };

            remoteVncPort = lib.mkOption {
              type = lib.types.port;
              default = 5900;
              description = "VNC port listening on target localhost.";
            };

            localVncPort = lib.mkOption {
              type = lib.types.nullOr lib.types.port;
              default = null;
              description = "Local forwarded VNC port (null auto-allocates a free port).";
            };

            extraViewerArgs = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = "Extra CLI flags passed to vncviewer (e.g. [ \"-FullScreen\" ]).";
            };
          };
        }
      );

      mkClientTarget =
        name: targetCfg:
        let
          binName = "vnc-${name}";
          pickFreePort = "${pkgs.python3}/bin/python3 -c 'import socket; s=socket.socket(); s.bind((\"127.0.0.1\",0)); print(s.getsockname()[1]); s.close()'";
          localPortExpr =
            if targetCfg.localVncPort != null then
              ''"${toString targetCfg.localVncPort}"''
            else
              "$(${pickFreePort})";
          identityArg = lib.optionalString (
            targetCfg.identityFile != null
          ) "-i ${lib.escapeShellArg targetCfg.identityFile}";

          wrapper = pkgs.writeShellScriptBin binName ''
            set -euo pipefail

            CTRL_SOCK="/tmp/${binName}-$UID-$$.sock"
            TARGET="${targetCfg.user}@${targetCfg.host}"
            LOCAL_VNC_PORT=${localPortExpr}

            cleanup() {
              ${pkgs.openssh}/bin/ssh -S "$CTRL_SOCK" -O exit "$TARGET" 2>/dev/null || true
            }
            trap cleanup EXIT INT TERM

            if ! ${pkgs.openssh}/bin/ssh -f -N -M -S "$CTRL_SOCK" \
              -o ExitOnForwardFailure=yes \
              -o ConnectTimeout=10 \
              -p ${toString targetCfg.sshPort} \
              ${identityArg} \
              -L "127.0.0.1:$LOCAL_VNC_PORT:127.0.0.1:${toString targetCfg.remoteVncPort}" \
              "$TARGET"; then
              ${pkgs.libnotify}/bin/notify-send -u critical \
                ${lib.escapeShellArg targetCfg.title} \
                "Gagal terhubung ke ${targetCfg.host}. Pastikan VPN/jaringan aktif." || true
              exit 1
            fi

            ${pkgs.tigervnc}/bin/vncviewer ${lib.escapeShellArgs targetCfg.extraViewerArgs} "127.0.0.1:$LOCAL_VNC_PORT"
          '';

          desktopItem = pkgs.makeDesktopItem {
            name = binName;
            desktopName = targetCfg.title;
            genericName = "Remote Desktop Viewer";
            comment = targetCfg.comment;
            exec = "${wrapper}/bin/${binName}";
            icon = targetCfg.icon;
            categories = [
              "Network"
              "RemoteAccess"
            ];
            terminal = false;
          };
        in
        {
          packages = [
            wrapper
            desktopItem
          ];
          tmpfilesRules = lib.optional targetCfg.desktopShortcut "L+ %h/Desktop/${binName}.desktop - - - - ${desktopItem}/share/applications/${binName}.desktop";
        };

      servicePath = [
        "/run/current-system/sw"
        "/etc/profiles/per-user/${cfg.user}"
      ];

      serviceMemoryLimits = {
        MemoryHigh = "768M";
        MemoryMax = "1G";
      };

      builtTargets = lib.mapAttrsToList mkClientTarget cfg.client.targets;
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

        onDemand = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Start Xvnc only when a VNC client connects via systemd socket activation.";
        };

        user = lib.mkOption {
          type = lib.types.str;
          default = user.name;
          description = "Default user account for VNC server and client SSH connections.";
        };

        display = lib.mkOption {
          type = lib.types.int;
          default = 1;
          description = "Virtual X display number for Xvnc (e.g., 1 for :1, separate from physical :0).";
        };

        port = lib.mkOption {
          type = lib.types.port;
          default = 5900;
          description = "Localhost TCP port for VNC server connections.";
        };

        resolution = lib.mkOption {
          type = lib.types.str;
          default = "1366x768";
          description = "Virtual screen resolution (WIDTHxHEIGHT).";
        };

        depth = lib.mkOption {
          type = lib.types.enum [
            16
            24
          ];
          default = 16;
          description = "Color depth in bits (16 halves framebuffer RAM and improves responsiveness).";
        };

        sessionCommand = lib.mkOption {
          type = lib.types.str;
          default = "cinnamon-session";
          description = "Desktop session or window manager command launched inside Xvnc.";
        };

        client.targets = lib.mkOption {
          type = lib.types.attrsOf clientTargetSubmodule;
          default = { };
          description = "Declarative VNC remote targets with auto-SSH wrappers and desktop icons.";
        };
      };

      config = lib.mkMerge [
        (lib.mkIf cfg.enable {
          assertions = [
            {
              assertion = isXvnc;
              message = "nixos.services.vnc.backend = \"wayvnc\" is not implemented yet; use \"xvnc\" for now.";
            }
            {
              assertion = cfg.display >= 1;
              message = "nixos.services.vnc.display must be >= 1 to avoid colliding with physical display :0.";
            }
          ];

          environment.systemPackages = with pkgs; [
            tigervnc
            xsetroot
          ];

          users.users.${cfg.user}.linger = true;

          systemd.user.sockets.vnc-virtual = lib.mkIf (isXvnc && cfg.onDemand) {
            description = "TigerVNC On-Demand Socket (127.0.0.1:${toString cfg.port})";
            wantedBy = [ "sockets.target" ];
            socketConfig = {
              ListenStream = "127.0.0.1:${toString cfg.port}";
              Accept = true;
              MaxConnections = 2;
            };
          };

          systemd.user.services."vnc-virtual@" = lib.mkIf (isXvnc && cfg.onDemand) {
            description = "TigerVNC On-Demand Isolated Session (:${toString cfg.display})";
            path = servicePath;
            serviceConfig = serviceMemoryLimits // {
              ExecStart = "${xvncInetdScript}";
              StandardInput = "socket";
              StandardOutput = "inherit";
              StandardError = "journal";
            };
          };

          systemd.user.services.vnc-virtual = lib.mkIf (isXvnc && !cfg.onDemand) {
            description = "TigerVNC Isolated Virtual Desktop (:${toString cfg.display})";
            after = [ "network.target" ];
            wantedBy = [ "default.target" ];
            path = servicePath;
            serviceConfig = serviceMemoryLimits // {
              ExecStart = "${xvncPersistentScript}";
              Restart = "on-failure";
              RestartSec = 3;
            };
          };
        })

        (lib.mkIf (cfg.client.targets != { }) {
          environment.systemPackages = lib.concatMap (t: t.packages) builtTargets;
          systemd.user.tmpfiles.rules = lib.concatMap (t: t.tmpfilesRules) builtTargets;
        })
      ];
    };
}
