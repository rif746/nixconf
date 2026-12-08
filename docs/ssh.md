# SSH and Cloudflare Access Browser SSH

The `nixos.services.ssh` module in `modules/nixos/services/ssh.nix` configures the OpenSSH server and global client aliases.

## Module Options

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `nixos.services.ssh.enable` | `bool` | `false` | Enable the OpenSSH server and client configuration. |
| `nixos.services.ssh.passwordAuth.enable` | `bool` | `false` | Enable password and keyboard-interactive authentication. |
| `nixos.services.ssh.trustedCA` | `listOf str` | `[]` | List of trusted SSH Certificate Authority (CA) public keys written to `/etc/ssh/trusted-ca.pub`. |
| `nixos.services.ssh.allowedUsers` | `listOf str` | `[ user.name ]` | Users allowed to log in. |
| `nixos.services.ssh.authorizedKeys` | `listOf str` | `[]` | Public keys installed for each allowed user. |
| `nixos.services.ssh.hosts` | `attrsOf submodule` | `{}` | Aliases rendered into `/etc/ssh/ssh_config`. Each alias requires `hostname`; `user`, `port`, `identityFile` default to `null`, and `extraConfig` defaults to `""`. |

When enabled, the module listens on port `22`, opens the firewall, disables root login and X11 forwarding, enables public-key authentication, and limits access to `allowedUsers`. Password authentication is off unless explicitly enabled. The global `Host *` client configuration enables agent forwarding of keys, keepalives, compression, and hashed known hosts.

## Trusted CA Keys (`trustedCA`)

Any CA public keys declared under `nixos.services.ssh.trustedCA` are deduplicated, trimmed, and written to `/etc/ssh/trusted-ca.pub`, which is passed to `services.openssh.settings.TrustedUserCAKeys`:

```nix
nixos.services.ssh = {
  enable = true;
  passwordAuth.enable = true;
  trustedCA = [
    "ecdsa-sha2-nistp256 AAAA... open-ssh-ca@cloudflareaccess.org"
  ];
};
```

> **Note:** `TrustedUserCAKeys` only accepts SSH **Certificate Authority** public keys—do not place standard user public keys (`ssh-ed25519` from Termius or mobile clients) in `trustedCA`; add those to `nixos.services.ssh.authorizedKeys` instead.

## Host Aliases

Declare aliases under `nixos.services.ssh.hosts` to use them with ordinary OpenSSH commands:

```nix
nixos.services.ssh.hosts."<hostname>" = {
  hostname = "<subdomain>";
  user = "<user>";
  port = 22;
};
```

Fields `user`, `port`, and `identityFile` are optional. `extraConfig` accepts additional OpenSSH directives as lines.

## Cloudflare Access Browser SSH

The module includes `hmac-sha2-256` and `hmac-sha2-512` in `services.openssh.settings.Macs`, alongside the NixOS defaults `hmac-sha2-512-etm@openssh.com`, `hmac-sha2-256-etm@openssh.com`, and `umac-128-etm@openssh.com`. These non-ETM MACs allow Cloudflare Browser Rendering SSH to negotiate successfully.

### Short-Lived Certificates vs. Manual Password Login

- **With a Cloudflare Short-Lived Certificate attached to the Access application:** Browser SSH automatically authenticates using the **email prefix (text before `@`)** of the Cloudflare login account as the target Linux username. Ensure the Cloudflare account's email prefix matches an allowed Linux user (for example, `syarif@...` for user `syarif`).
- **Without a Short-Lived Certificate:** Detaching the SSH short-lived certificate under **Zero Trust → Access controls → Service credentials → SSH** keeps Cloudflare Access authentication in front of the endpoint while prompting for a Linux username and Unix password (or private key) inside the browser terminal.

To fully terminate a Browser SSH session, exit the shell with `exit` or `Ctrl+D`, then end the Cloudflare Access browser session by visiting:

```text
https://<subdomain>/cdn-cgi/access/logout
```
