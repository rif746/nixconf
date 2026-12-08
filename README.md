# ❄️ NixOS & Home Manager Configuration

This repository contains the NixOS system and Home Manager user environment configuration, built declaratively, modularly, and on top of **Flakes** (`flake-parts`).

---

## 🏗️ Architecture & Design Principles

1. **Single Source of Truth (`specialArgs.user`)**  
   User metadata (name, description, hashed password, default shell, and HM feature profile) is explicitly defined at the host level (`modules/hosts/<hostname>/default.nix`) and injected through `specialArgs`. There are no longer isolated, separate HM profiles.

2. **Separation of System and User Scope**
   - `modules/nixos/`: OS/system-level settings (hardware, display manager, bootloader, system services).
   - `modules/features/` & `modules/home/`: User-space settings (CLI tools, GUI apps, dotfiles, shell configs).

3. **Inter-Module Communication (`osConfig`)**  
   Home Manager modules safely read the active status of NixOS system services through `osConfig.nixos.*` to avoid *infinite recursion errors*.

4. **Dynamic & Granular CLI Integration**  
   - The terminal shell is resolved dynamically through the path `(./. + "/_${user.shell}.nix")`.
   - Developer tools are split into granular modules (`vcs.nix`, `neovim/`, `direnv`, `devenv`).
   - The **Starship** prompt is fully configured through Nix attributes (`programs.starship.settings`) with visual VCS indicators (Nerd Font glyphs), multiple language runtimes, `devenv`, and `nix-shell`.

---

## 📂 Directory Structure

```text
.
├── flake.nix
├── docs/                          # Service and remote access guides
│   ├── cloudflare.md
│   ├── code-server.md
│   ├── ssh.md
│   ├── tailscale.md
│   └── vnc.md
├── modules/
│   ├── features/                  # Home Manager feature modules (user space)
│   │   ├── apps/                  # GUI applications (browser, communications, godot, jetbrains)
│   │   └── cli/                   # CLI tools (vcs, neovim, llm, shell)
│   │       ├── shell/             # Main shell module & dynamic _<shell>.nix loader
│   │       └── vcs.nix            # Version Control System (Git, LazyGit, GitHub CLI)
│   ├── hosts/                     # Host-specific definitions
│   │   ├── ideacentre-aio/        # IdeaCentre AIO host and hardware configuration (_hardware.nix)
│   │   ├── lowend-pc/             # Low-end PC host and hardware configuration (_hardware.nix)
│   │   └── pc-a520m/              # AMD A520M host and hardware configuration (_hardware.nix)
│   └── nixos/                     # NixOS system-space modules
│       ├── desktop/               # Desktop Environment (Plasma 6, Cinnamon, DWM)
│       ├── services/              # System services (ssh, tailscale, cloudflared, code-server, vnc, webserver)
│       │   ├── cloudflared.nix
│       │   ├── code-server.nix
│       │   ├── ssh.nix
│       │   ├── tailscale.nix
│       │   ├── vnc.nix
│       │   └── webserver/
│       ├── system/                # Core OS (bootloader, audio, joystick, users)
│       └── tools/                 # System tools (Cloudflare WARP, gaming, virtualization)
│           └── warp.nix           # nixos.tools.cloudflare-warp
```

---

## ⚙️ Main Namespace Options

### NixOS (`nixos.*`)

| Option | Type | Description |
| --- | --- | --- |
| `nixos.desktop.plasma.enable` | `bool` | Enable the KDE Plasma 6 desktop environment |
| `nixos.desktop.cinnamon.enable` | `bool` | Enable the Cinnamon desktop environment |
| `nixos.services.ssh.enable` | `bool` | Enable hardened OpenSSH server and global host aliases; configure `passwordAuth.enable`, `trustedCA` (`listOf str`, default `[]`), `allowedUsers` (`listOf str`, default `[ user.name ]`), `authorizedKeys` (`listOf str`, default `[]`), and `hosts` (default `{}`) |
| `nixos.services.tailscale.enable` | `bool` | Enable Tailscale mesh VPN (`services.tailscale`) with `exitNode.enable` (`bool`, default `false`) and trusted `tailscale0` firewall rules |
| `nixos.services.cloudflared.enable` | `bool` | Enable Cloudflare Tunnel; `package` selects the `cloudflared` package and `tunnels` (default `{}`) defines tunnel credentials, WARP routing, fallback service, and ingress |
| `nixos.services.code-server.enable` | `bool` | Enable localhost-bound browser VS Code (`code-server`) with `onDemand` socket activation (default `true`), `idleTimeout` (`"15m"`), `port` (`8080`), `auth` (`"password"` or `"none"`), `hashedPassword`, `extraPackages`, and `extensions` |
| `nixos.services.vnc.enable` | `bool` | Enable localhost-bound virtual VNC (`backend` `"xvnc"`, `onDemand` default `true`, `user` default `user.name`, `display` `1`, `port` `5900`, `resolution` `"1366x768"`, `depth` `16`, `sessionCommand` `"cinnamon-session"`, automatic audio muting, and `client.targets`) |
| `nixos.services.webserver.enable` | `bool` | Local web development stack (Apache, PHP 8.3/8.5, MariaDB, Dnsmasq, `mkcert`) with `domainName` (default `"test"`), `tailscaleIp`, `mailpitDomain` (default `"mailpit"`), and the `web` CLI (`link`, `proxy`, `unlink`, `links`) |
| `nixos.tools.cloudflare-warp.enable` | `bool` | Enable the Cloudflare WARP service (`services.cloudflare-warp`); this option is under `nixos.tools`, not `nixos.services` |
| `nixos.tools.gaming.enable` | `bool` | Enable the gaming environment (Steam, GameMode) |
| `nixos.tools.virtualisation.kvm.enable` | `bool` | KVM / QEMU and Libvirtd virtualization |
| `nixos.tools.virtualisation.docker.enable` | `bool` | Docker container engine |

The `ideacentre-aio` host currently enables SSH (with password authentication and `trustedCA`), Tailscale (as an exit node), a Cloudflare Tunnel (for SSH, VNC, and `code-server`), on-demand `xvnc`, on-demand `code-server`, and the local `webserver` stack bound to Tailscale. `lowend-pc` and `pc-a520m` do not enable these remote services.

### Home Manager (`features.*`)

| Option | Type | Description |
| --- | --- | --- |
| `features.apps.browser.enable` | `bool` | Browser suite with XDG default browser wrapper |
| `features.apps.godot.enable` | `bool` | Godot Engine (with optional `mono.enable` for C#) |
| `features.apps.jetbrains.enable` | `bool` | JetBrains IDEs (PhpStorm, DataGrip, PyCharm, etc.) |
| `features.cli.vcs.enable` | `bool` | Modular VCS toolchain (Git, LazyGit, GH CLI) |
| `features.cli.nvim.enable` | `bool` | Neovim (Nixvim) setup with LSP (PHP/Blade, Go, Rust), snippets, surround, and autopairs |
| `features.cli.llm.enable` | `bool` | CLI LLM tools wrapper |

---

## 🚀 Usage

### 1. Hardware Initialization (Required for New Clones or Machines)

Each machine (host/VM) has disk UUIDs and specific kernel modules. When cloning the repository or adding a new host, **always generate the hardware configuration in the target host directory**:

```bash
# 1. Generate the hardware configuration directly in the host-specific directory
sudo nixos-generate-config --dir modules/hosts/<hostname>

# 2. Change to the host directory
cd modules/hosts/<hostname>

# 3. Rename hardware-configuration.nix to _hardware.nix
mv hardware-configuration.nix _hardware.nix

# 4. Remove the generated configuration.nix (to avoid disrupting the Flake structure)
rm configuration.nix
```

> **Note:** Ensure the host module (`modules/hosts/<hostname>/default.nix`) imports `./_hardware.nix`.

### 2. Service & Remote Access Guides

- [Tailscale mesh VPN, Split DNS, and remote access](docs/tailscale.md)
- [SSH server and Cloudflare Access Browser SSH](docs/ssh.md)
- [Cloudflare Tunnel and WARP setup](docs/cloudflare.md)
- [On-demand code-server (Browser VS Code)](docs/code-server.md)
- [Secure VNC access over Tailscale, WARP, and SSH](docs/vnc.md)

### 3. Build and Switch the Configuration

To apply configuration changes to a machine (for example, `ideacentre-aio` or `pc-a520m`):

```bash
# Use the shell module's built-in alias:
rebuild .#<hostname>

# Or use the native NixOS command:
sudo nixos-rebuild switch --flake .#<hostname>
```

### 4. Store Cleanup (Garbage Collection)

```bash
# Use the built-in alias:
nix-clear

# Or use the native command:
sudo nix-collect-garbage -d
```

### 5. Adding a New Host

1. Create a new directory under `modules/hosts/<hostname>/`.
2. Follow the **Hardware Initialization** steps above to create `_hardware.nix`.
3. Create `default.nix` in that host directory, then declare `specialArgs.user` and its feature profile.
4. Register the new host in `flake.nix`.
