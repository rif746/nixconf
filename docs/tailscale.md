# Tailscale Mesh VPN and Remote Access

The `nixos.services.tailscale` module in `modules/nixos/services/tailscale.nix` configures Tailscale peer-to-peer mesh networking, optional exit-node routing, and firewall rules for private access to SSH, VNC, and local `*.<domainName>` web services.

## Module Options

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `nixos.services.tailscale.enable` | `bool` | `false` | Enable `services.tailscale` and install the `tailscale` CLI. |
| `nixos.services.tailscale.exitNode.enable` | `bool` | `false` | Advertise this host as a Tailscale exit node (`useRoutingFeatures = "both"` instead of `"client"`). |

When enabled, the module automatically configures the NixOS firewall to trust the `tailscale0` interface and sets `networking.firewall.checkReversePath = "loose"` so return packets and exit-node traffic are not dropped.

## Initial Host Setup

Declare the service in your host module:

```nix
nixos.services.tailscale = {
  enable = true;
  exitNode.enable = true;
};
```

After rebuilding and switching the host, authenticate the node once:

```sh
# Standard node:
sudo tailscale up

# Or advertise as an exit node:
sudo tailscale up --advertise-exit-node
```

If advertising as an exit node, approve the **Exit Node** route in the **Tailscale Admin Console → Machines**.

## Local Development Domains (`*.<domainName>`) and Root CA over Tailscale

When both `nixos.services.tailscale.enable` and `nixos.services.webserver.enable` are active:

1. `dnsmasq` listens on both `lo` and `tailscale0` (`bind-dynamic = true`, `local = "/<domainName>/"`) and resolves `*.<domainName>` (default `*.test`) directly to `nixos.services.webserver.tailscaleIp`.
2. Apache serves an unredirected HTTP endpoint at `http://ca.<domainName>` (and `http://<tailscaleIp>`) that downloads the persistent `mkcert` Root CA (`development-rootCA.crt`).

### Configuring Tailscale Split DNS

To resolve `*.<domainName>` from phones, tablets, or remote laptops connected to your Tailnet:

1. Open **Tailscale Admin Console → DNS → Nameservers**.
2. Click **Add nameserver → Custom**, enter your host's Tailscale IPv4 address (for example, `100.101.70.19`), toggle **Restrict to domain**, and enter your configured `domainName` (default `test`).
3. On client devices (such as Android or Linux), visit `http://ca.test` in a browser to download `development-rootCA.crt` and install it into the device's trusted CA store so local HTTPS sites load without certificate warnings.

## Coexistence with OpenSSH (`sshd`)

Do **not** enable Tailscale SSH (`--ssh`) if you rely on OpenSSH Unix password authentication or `TrustedUserCAKeys` over Tailscale. `tailscaled` intercepts TCP port `22` on `tailscale0` before packets reach `sshd`, and Tailscale SSH does not support Unix passwords.

If `--ssh` was previously enabled, disable it persistently on the host:

```sh
sudo tailscale set --ssh=false
```
