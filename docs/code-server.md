# On-Demand `code-server` (Browser VS Code)

The `nixos.services.code-server` module in `modules/nixos/services/code-server.nix` runs a browser-based VS Code instance bound to localhost, paired with `systemd-socket-proxyd` so it consumes zero RAM when idle and wakes automatically on incoming connections.

## Module Options

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `nixos.services.code-server.enable` | `bool` | `false` | Enable `code-server`. |
| `nixos.services.code-server.onDemand` | `bool` | `true` | Activate `code-server` via `systemd` socket activation and stop it after `idleTimeout`. |
| `nixos.services.code-server.idleTimeout` | `str` | `"15m"` | Idle duration after all browser tabs close before stopping `code-server`. |
| `nixos.services.code-server.package` | `package` | `pkgs.code-server` | Base `code-server` package. |
| `nixos.services.code-server.user` | `str` | `user.name` | User account running `code-server`. |
| `nixos.services.code-server.group` | `str` | `"users"` | Primary group running `code-server`. |
| `nixos.services.code-server.host` | `str` | `"127.0.0.1"` | Public/local listen address exposed by the proxy socket (or directly by `code-server` when `onDemand = false`). |
| `nixos.services.code-server.port` | `port` | `8080` | Local TCP port exposed for `code-server` (must be `<= 55535` when `onDemand = true`). |
| `nixos.services.code-server.auth` | `enum` `"password"` / `"none"` | `"password"` | Authentication mode. Use `"none"` only when gated behind Cloudflare Access. |
| `nixos.services.code-server.hashedPassword` | `nullOr str` | `null` | Argon2 password hash. When `null`, `code-server` auto-generates a password in `~/.config/code-server/config.yaml`. |
| `nixos.services.code-server.extraPackages` | `listOf package` | `[ git ripgrep fd curl ]` | Extra CLI packages added to the integrated terminal `PATH` alongside `/etc/profiles/per-user/<user>`. |
| `nixos.services.code-server.extensions` | `listOf package` | `[]` | Declarative extensions from `pkgs.vscode-extensions`. |

## How On-Demand Activation Works

Because `code-server` (Node.js) does not natively accept `systemd` socket file descriptors, the module splits activation into two units when `onDemand = true`:

1. **`code-server-proxy.socket`** listens on `127.0.0.1:8080`.
2. When a browser connects, **`code-server-proxy.service`** starts **`code-server.service`** on internal port `cfg.port + 10000` (`18080`).
3. A `postStart` readiness probe polls `127.0.0.1:18080` before handing off the connection so the first page load does not hit a `502 Bad Gateway` during cold start.
4. Once all browser tabs close and `idleTimeout` (`15m`) expires, `systemd-socket-proxyd` exits and `StopWhenUnneeded = true` automatically stops `code-server.service`.

## Authentication and Password Setup

Enable the service in your host module:

```nix
nixos.services.code-server = {
  enable = true;
  onDemand = true;
  idleTimeout = "15m";
};
```

After rebuilding, retrieve the auto-generated login password:

```sh
grep '^password:' ~/.config/code-server/config.yaml
```

To configure a declarative password hash instead, generate an Argon2 hash and assign it to `hashedPassword`:

```sh
echo -n 'your-password' | nix run nixpkgs#libargon2 -- "$(head -c 20 /dev/random | base64)" -e
```

## Exposing `code-server` Over HTTPS

### Local HTTPS Domain via `web proxy` (Tailscale / Local)

Use the `web` CLI's reverse proxy support (which configures SSL and WebSocket upgrades automatically):

```sh
web proxy 8080 code
```

You can then open `https://code.test` (or `https://code.<domainName>`) from your desktop or mobile browser over Tailscale.

### Public Access via Cloudflare Tunnel

Add an ingress rule pointing your public subdomain to the local proxy port:

```nix
nixos.services.cloudflared.tunnels."<UUID>".ingress = {
  "ideacentre-code.syarifubaidillah.my.id" = "[http://127.0.0.1:8080](http://127.0.0.1:8080)";
};
```

## Verification

```sh
# Socket should always be active (listening)
systemctl status code-server-proxy.socket

# Service stays inactive until accessed in a browser, then becomes active
systemctl is-active code-server.service
```
