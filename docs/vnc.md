# Secure VNC over Tailscale, WARP, and SSH

The `nixos.services.vnc` module in `modules/nixos/services/vnc.nix` runs an isolated virtual desktop through TigerVNC (`Xvnc`) with automatic audio muting, on-demand socket activation, and optional declarative client shortcuts. VNC is bound exclusively to `127.0.0.1` and accessed over an SSH tunnel.

## Module Options

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `nixos.services.vnc.enable` | `bool` | `false` | Enable the localhost-bound virtual desktop server. |
| `nixos.services.vnc.backend` | `enum` `"xvnc"` / `"wayvnc"` | `"xvnc"` | `xvnc` is implemented; `wayvnc` is reserved and currently fails an assertion. |
| `nixos.services.vnc.onDemand` | `bool` | `true` | Start `Xvnc` only when a client connects via `systemd` socket activation (`vnc-virtual.socket`). |
| `nixos.services.vnc.user` | `str` | `user.name` | User running the VNC service and default SSH user for client targets; enables `linger` for this user. |
| `nixos.services.vnc.display` | `int` | `1` | Virtual X display number (`:1`, isolated from physical `:0`). |
| `nixos.services.vnc.port` | `port` | `5900` | Local VNC TCP port. |
| `nixos.services.vnc.resolution` | `str` | `"1366x768"` | Virtual screen dimensions (`WIDTHxHEIGHT`). |
| `nixos.services.vnc.depth` | `enum` `16` / `24` | `16` | Color depth in bits (`16` halves framebuffer RAM and improves responsiveness). |
| `nixos.services.vnc.sessionCommand` | `str` | `"cinnamon-session"` | Desktop or window-manager command launched inside `Xvnc`. |
| `nixos.services.vnc.client.targets` | `attrsOf submodule` | `{}` | Declarative VNC remote targets generating `vnc-<name>` SSH-tunneled wrappers and `.desktop` shortcuts. |

## Session Isolation and Audio Muting

- **On-Demand Mode (`onDemand = true`):** `vnc-virtual.socket` listens on `127.0.0.1:5900` (`Accept = true`, `MaxConnections = 2`) and spawns an isolated `vnc-virtual@.service` (`Xvnc -inetd -NeverShared`) per connection, capped at `MemoryHigh = 768M` / `MemoryMax = 1G`. When `onDemand = false`, `vnc-virtual.service` runs persistently with `-AlwaysShared`.
- **Automatic Audio Muting:** Before launching `dbus-run-session`, the session wrapper creates a PulseAudio/PipeWire null sink named `vnc_mute` (`VNC_Muted_Output`) and exports `PULSE_SINK="vnc_mute"` and `PIPEWIRE_NODE="vnc_mute"` so audio played inside the remote session stays silent on the host's physical speakers.

## First-Time Setup and Verification

As the configured VNC user (do not use `sudo`), initialize the `VncAuth` password file (note that `VncAuth` uses up to the first **8 characters**):

```sh
mkdir -p ~/.config/vnc
vncpasswd ~/.config/vnc/passwd
chmod 600 ~/.config/vnc/passwd
```

After rebuilding and switching the host, verify the user socket (for `onDemand = true`) or service (for `onDemand = false`):

```sh
# On-demand mode (default):
systemctl --user status vnc-virtual.socket

# Persistent mode (onDemand = false):
systemctl --user status vnc-virtual.service
```

## Connecting from Clients

### Declarative NixOS Client Wrapper

You can define remote VNC targets on a NixOS client under `nixos.services.vnc.client.targets`:

```nix
nixos.services.vnc.client.targets.ideacentre = {
  title = "IdeaCentre AIO (VNC)";
  host = "100.101.70.19"; # Tailscale IP or hostname
  user = "syarif";
};
```

This generates a `vnc-ideacentre` command and desktop shortcut that automatically opens a temporary SSH tunnel (`ssh -L`) and launches `vncviewer`.

### Manual NixOS / Linux Client

Use TigerVNC's `-via` option over Tailscale or WARP:

```sh
vncviewer -via syarif@100.101.70.19 127.0.0.1:5900
```

### Android Client (AVNC)

1. Connect to your **Tailscale** network (or Cloudflare WARP).
2. In **AVNC**, create a new server profile with **Host** `127.0.0.1`, **Port** `5900`, and **Password** set to your `~/.config/vnc/passwd` password.
3. Enable **SSH Tunnel** in the same profile, set **Host** to `100.101.70.19`, **Port** `22`, **Username** `syarif`, and authenticate with your SSH key or Unix password.
