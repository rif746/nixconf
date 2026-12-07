# SSH and Cloudflare Access Browser SSH

The `nixos.services.ssh` module in `modules/nixos/services/ssh.nix` configures the OpenSSH server and global client aliases.

## Module Options

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `nixos.services.ssh.enable` | `bool` | `false` | Enable the OpenSSH server and client configuration. |
| `nixos.services.ssh.passwordAuth.enable` | `bool` | `false` | Enable password and keyboard-interactive authentication. |
| `nixos.services.ssh.allowedUsers` | `listOf str` | `[ user.name ]` | Users allowed to log in. |
| `nixos.services.ssh.authorizedKeys` | `listOf str` | `[]` | Public keys installed for each allowed user. |
| `nixos.services.ssh.hosts` | `attrsOf submodule` | `{}` | Aliases rendered into `/etc/ssh/ssh_config`. Each alias requires `hostname`; `user`, `port`, `identityFile` default to `null`, and `extraConfig` defaults to `""`. |

When enabled, the module listens on port `22`, opens the firewall, disables root login and X11 forwarding, enables public-key authentication, and limits access to `allowedUsers`. Password authentication is off unless explicitly enabled. The global `Host *` client configuration enables agent forwarding of keys, keepalives, compression, and hashed known hosts. The module also installs the Cloudflare Access CA public key at `/etc/ssh/cloudflare_ca.pub` and configures it as `TrustedUserCAKeys`.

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

The module trusts the Cloudflare Access Short-Lived Certificate authority using:

```text
TrustedUserCAKeys = "/etc/ssh/cloudflare_ca.pub"
```

It also adds `hmac-sha2-256` and `hmac-sha2-512` to `services.openssh.macs`, alongside the NixOS defaults `hmac-sha2-512-etm@openssh.com`, `hmac-sha2-256-etm@openssh.com`, and `umac-128-etm@openssh.com`. These non-ETM MACs allow Cloudflare Browser Rendering SSH to negotiate successfully.

To fully terminate a Browser SSH session, exit the shell with `exit` or `Ctrl+D`, then end the Cloudflare Access browser session by visiting:

```text
https://<subdomain>/cdn-cgi/access/logout
```