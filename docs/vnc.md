# Secure VNC over WARP and SSH

The `nixos.services.vnc` module in `modules/nixos/services/vnc.nix` runs an isolated virtual desktop through TigerVNC. Pair it with an active WARP connection and an SSH tunnel; VNC is not exposed beyond localhost.

## Module Options

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `nixos.services.vnc.enable` | `bool` | `false` | Enable the localhost-bound virtual desktop server. |
| `nixos.services.vnc.backend` | enum `"xvnc"` / `"wayvnc"` | `"xvnc"` | `xvnc` is implemented; `wayvnc` is reserved and currently fails an assertion. |
| `nixos.services.vnc.user` | `str` | `"syarif"` | User running the VNC service; that user's `linger` is enabled. |
| `nixos.services.vnc.display` | `int` | `1` | Xvnc display number (`:1`). |
| `nixos.services.vnc.port` | `port` | `5900` | Local VNC TCP port. |
| `nixos.services.vnc.resolution` | `str` | `"1920x1080"` | Virtual screen dimensions. |
| `nixos.services.vnc.sessionCommand` | `str` | `"cinnamon-session"` | Desktop or window-manager command launched in the virtual display. |

The current `xvnc` backend binds strictly to `127.0.0.1:5900`, uses VNC password authentication, runs the session inside `dbus-run-session`, and is managed as the user service `vnc-virtual`. The default display `:1` is separate from the physical desktop `:0`. `wayvnc` support is planned but not implemented.

## First-time Setup and Verification

As the configured VNC user, initialize the password file:

```sh
mkdir -p ~/.config/vnc
vncpasswd ~/.config/vnc/passwd
```

After rebuilding and switching the host, verify the user service and local listener:

```sh
systemctl --user status vnc-virtual
ss -tlnp | grep :5900
```

The password file must exist before the service can start. Ensure the user session manager is available; the module enables `linger` so the service can run without a physical login.

## Connecting from Clients

Activate WARP on the client first. The target host's VNC port remains localhost-only, so no firewall port is opened; access is carried by an SSH tunnel.

### NixOS client

Use TigerVNC's `-via` option to create the SSH tunnel and connect to the forwarded local endpoint:

```sh
vncviewer -via <user>@<subdomain> 127.0.0.1:5900
```

### Android client

In **AVNC**, enable its built-in **SSH Tunnel**, set the SSH host to `<subdomain>` and port to `22`, and set the VNC target to `127.0.0.1:5900`. Authenticate the SSH tunnel as `<user>` and enter the VNC password when prompted.

Alternatively, configure local port forwarding in Termius from a local port to `127.0.0.1:5900` on `<subdomain>:22`, then point the Android VNC client to the forwarded localhost port.