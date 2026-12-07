# Cloudflare Tunnel and WARP

This guide covers the `nixos.services.cloudflared` tunnel module and the separate `nixos.tools.cloudflare-warp` client toggle. The WARP option is defined in `modules/nixos/tools/warp.nix`; the repository does not define `nixos.services.cloudflare-warp`.

## Target Host Tunnel

The `nixos.services.cloudflared` module in `modules/nixos/services/cloudflared.nix` provides:

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `nixos.services.cloudflared.enable` | `bool` | `false` | Enable `cloudflared` and install its package. |
| `nixos.services.cloudflared.package` | package | Nixpkgs `cloudflared` | Package used by the service. |
| `nixos.services.cloudflared.tunnels` | `attrsOf submodule` | `{}` | Declarative tunnel definitions keyed by tunnel UUID. |
| `tunnels.<UUID>.credentialsFile` | `str` | `/etc/secrets/cloudflared-tunnel.json` | Tunnel credentials file path. |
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

`systemd-tmpfiles` creates `/etc/secrets` as root-owned mode `0700` and applies root-owned mode `0600` to the configured credentials file on activation. Configure the matching UUID declaratively:

```nix
nixos.services.cloudflared = {
  enable = true;
  tunnels."<UUID>" = {
    credentialsFile = "/etc/secrets/cloudflared-tunnel.json";
    warpRouting.enable = true;
    default = "http_status:404";
    ingress = {
      "<subdomain>" = "ssh://127.0.0.1:22";
    };
  };
};
```

## Cloudflare One Zero Trust Dashboard

For private host access through WARP, configure the Zero Trust dashboard:

1. Under **Networks → Routes**, add the target host's private LAN IPv4 address as a `/32` CIDR.
2. Under **Team & Resources → Devices → Device profiles**, set **Service mode** to **Gateway with WARP**. Remove the relevant local LAN subnets from **Split Tunnels (Exclude)** so traffic to the host uses WARP.
3. Under **Settings → Network → Firewall**, enable **Proxy** for both **TCP** and **UDP**.
4. Under **Traffic policies → Firewall policies → DNS**, create these policies in order:
   - Priority #1: **Block** where **Query Type is AAAA** for `<subdomain>`.
   - Priority #2: **Override** `<subdomain>` to the host's private LAN IPv4 address.

The AAAA block prevents clients from preferring an unreachable IPv6 address when the override provides a private IPv4 destination.

## WARP Client Setup

On a NixOS client, permit the unfree package in the flake's Nixpkgs configuration (for example, with an `allowUnfreePredicate` that allows `cloudflare-warp`), then enable:

```nix
nixos.tools.cloudflare-warp.enable = true;
```

The module enables `services.cloudflare-warp`. Register once using your Cloudflare Zero Trust team name and connect:

```sh
warp-cli registration organization <team-name>
warp-cli connect
```

If the organization registration flow is unavailable in a minimal Wayland or CLI session, use the manual `warp-cli registration token` flow and follow the CLI prompts, then run `warp-cli connect`.

On Android, use **Cloudflare One Agent** and disable Android **Private DNS** so Cloudflare Gateway DNS Override policies can take effect.

## Troubleshooting

| Symptom | Resolution |
| --- | --- |
| Browser SSH reports a MAC negotiation error | Ensure `hmac-sha2-256` and `hmac-sha2-512` are included alongside the NixOS `-etm@openssh.com` defaults, then rebuild the target host. |
| Browser SSH redirects to an unauthorized page | Confirm the Access application and short-lived certificate policy authorize the user, then fully log out at `https://<subdomain>/cdn-cgi/access/logout` and retry. |
| The host name times out or resolves to an unusable IPv6 address | Check the DNS **AAAA** block and IPv4 override policies and their priority; check the WARP route and split-tunnel profile. |
| `cloudflared` reports a `cert.pem` route error | Repeat `cloudflared tunnel login` on the target host, ensure the intended Cloudflare account is authorized, then retry `create` or `route dns`. |