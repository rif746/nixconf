# Cloudflare Tunnel and WARP

This guide covers the `nixos.services.cloudflared` tunnel module and the separate `nixos.tools.cloudflare-warp` client toggle. The WARP option is defined in `modules/nixos/tools/warp.nix`; the repository does not define `nixos.services.cloudflare-warp`.

## Target Host Tunnel

The `nixos.services.cloudflared` module in `modules/nixos/services/cloudflared.nix` provides:

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `nixos.services.cloudflared.enable` | `bool` | `false` | Enable `cloudflared` and install its package. |
| `nixos.services.cloudflared.package` | `package` | Nixpkgs `cloudflared` | Package used by the service. |
| `nixos.services.cloudflared.tunnels` | `attrsOf submodule` | `{}` | Declarative tunnel definitions keyed by tunnel UUID. |
| `tunnels.<UUID>.credentialsFile` | `str` | `/etc/secrets/cloudflared-tunnel.json` | Runtime path to the tunnel credentials JSON file (must not be a `/nix/store` path). |
| `tunnels.<UUID>.warpRouting.enable` | `bool` | `false` | Enable WARP routing for private network access. |
| `tunnels.<UUID>.default` | `str` | `"http_status:404"` | Fallback ingress service. |
| `tunnels.<UUID>.ingress` | `attrsOf (str or submodule)` | `{}` | Hostname-to-service mapping; submodule entries require `service` and optionally accept `originRequest` (default `{}`). |

Initialize the tunnel out of band on the target host, outside version control:

```sh
cloudflared tunnel login
cloudflared tunnel create <hostname>
cloudflared tunnel route dns <hostname> <subdomain>
sudo install -d -m 0700 /etc/secrets
sudo install -m 0600 ~/.cloudflared/<UUID>.json /etc/secrets/cloudflared-tunnel.json
```

When tunnels are defined, `systemd-tmpfiles` creates `/etc/secrets` as root-owned mode `0700` and applies root-owned mode `0600` to each configured credentials file on activation. Configure the matching UUID declaratively:

```nix
nixos.services.cloudflared = {
  enable = true;
  tunnels."<UUID>" = {
    credentialsFile = "/etc/secrets/cloudflared-tunnel.json";
    default = "http_status:404";
    ingress = {
      "<ssh-subdomain>" = "ssh://localhost:22";
      "<vnc-subdomain>" = "tcp://localhost:5900";
      "<code-subdomain>" = "[http://127.0.0.1:8080](http://127.0.0.1:8080)";
    };
  };
};
```

## Cloudflare One Zero Trust Dashboard

### Identity Provider (Cloudflare Login vs. Email OTP)

To sign in to Browser SSH or protected web apps with your Cloudflare account instead of waiting for One-time PIN emails:

1. Open **Zero Trust Dashboard → Integrations → Identity providers → Add new identity provider → Cloudflare**, enable **Restrict to account members**, and save.
2. Under **Access controls → Applications → Edit → Authentication**, enable **Cloudflare** and uncheck **One-time PIN**.
3. Under **Policies**, ensure your **Allow** policy matches your Cloudflare login email address.

### Private Host Routing via WARP (Optional)

If using `warpRouting.enable = true` for private LAN IP access through WARP:

1. Under **Networks → Routes**, add the target host's private LAN IPv4 address as a `/32` CIDR.
2. Under **Team & Resources → Devices → Device profiles**, set **Service mode** to **Gateway with WARP** and remove the local LAN subnet from **Split Tunnels (Exclude)**.
3. Under **Settings → Network → Firewall**, enable **Proxy** for both **TCP** and **UDP**.
4. Under **Traffic policies → Firewall policies → DNS**, add:
   - Priority #1: **Block** where **Query Type is AAAA** for `<subdomain>`.
   - Priority #2: **Override** `<subdomain>` to the host's private LAN IPv4 address.

## WARP Client Setup

On a NixOS client, permit the unfree package in the flake's Nixpkgs configuration (for example, with an `allowUnfreePredicate` that allows `cloudflare-warp`), then enable:

```nix
nixos.tools.cloudflare-warp.enable = true;
```

Register once using your Cloudflare Zero Trust team name and connect:

```sh
warp-cli registration organization <team-name>
warp-cli connect
```

If the organization registration flow is unavailable in a minimal Wayland or CLI session, use `warp-cli registration token` and follow the CLI prompts, then run `warp-cli connect`.

On Android, use **Cloudflare One Agent** and disable Android **Private DNS** so Cloudflare Gateway DNS Override policies can take effect.

## Troubleshooting

| Symptom | Resolution |
| --- | --- |
| Browser SSH reports a MAC negotiation error | Ensure `hmac-sha2-256` and `hmac-sha2-512` are included in `services.openssh.settings.Macs`, then rebuild the target host. |
| Browser SSH shows `That account does not have access` | Update the Access application's **Policies** to allow the email address used to log in to Cloudflare, then log out at `https://<subdomain>/cdn-cgi/access/logout` and retry. |
| Browser SSH rejects login because the Cloudflare email prefix differs from your Linux username | Either create a matching Linux user or detach the SSH short-lived certificate under **Service credentials → SSH** so Browser SSH prompts for your Linux username and password. |
| `cloudflared` reports a `cert.pem` route error | Repeat `cloudflared tunnel login` on the target host, ensure the intended Cloudflare account is authorized, then retry `create` or `route dns`. |
