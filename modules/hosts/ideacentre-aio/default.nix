{ self, inputs, ... }: {
  flake.nixosConfigurations.ideacentre-aio = inputs.nixpkgs.lib.nixosSystem {
    specialArgs = {
      inherit inputs self;

      user = {
        name = "syarif";
        description = "Syarif Ubaidillah";
        # password generated using `mkpasswd -m sha-512`
        hashedPassword = "$6$UWsUyCZv7tULBZT7$QfJD6lWbXwKQaSH4adtYbnKkT4Wsy0KW6l2ws62rRjm6QZqTtcSs5Uisj7rA3PvUNSZYtvP/t4WESgs.mT43D0";
        shell = "fish";
        profile = {
          features = {
            apps = {
              browser.enable = true;
              kitty.enable = true;
              wine.enable = true;
            };
            development = {
              jetbrains = {
                phpstorm.enable = true;
                datagrip.enable = true;
              };
            };
            cli = {
              vcs = {
                enable = true;
                git.enable = true;
              };
              nvim.enable = true;
              llm = {
                enable = true;
                junie.enable = true;
              };
            };
          };
        };
      };
    };
    modules = [
      ./_hardware.nix

      { imports = builtins.attrValues self.nixosModules; }

      ({ pkgs, ... }: {
        networking.hostName = "ideacentre-aio";
        system.stateVersion = "26.05";

        nixos = {
          lowspec.enable = true;
          desktop.cinnamon.enable = true;
          services = {
            webserver = {
              enable = true;
              tailscaleIp = "100.101.70.19";
            };
            vnc = {
              enable = true;
              onDemand = true;
              resolution = "1366x768";
              depth = 16;
              sessionCommand = "cinnamon-session";
            };
            openvscode-server = {
              enable = true;
              port = 8800;
              onDemand = true;
              withoutConnectionToken = true;
            };
            ssh = {
              enable = true;
              passwordAuth.enable = true;
              trustedCA = [
                "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBEjl5yTxHYK30VpXF1T0fT4Kr+4eNtomOMEw03RJodKY9KUUduDvrNuZqGO041nEeQYETwOsKjFDEiRkyRijF3k= open-ssh-ca@cloudflareaccess.org"
              ];
            };
            tailscale = {
              enable = true;
              exitNode.enable = true;
            };
            cloudflared = {
              enable = true;
              tunnels."8b141cc2-8ae7-4354-8a34-4e34af53a265" = {
                credentialsFile = "/etc/secrets/cloudflared-tunnel.json";
                default = "http_status:404";
                ingress = {
                  "ideacentre-ssh.syarifubaidillah.my.id" = "ssh://localhost:22";
                  "ideacentre-code.syarifubaidillah.my.id" = "http://localhost:8800";
                  "ideacentre-vnc.syarifubaidillah.my.id" = "tcp://localhost:5900";
                };
              };
            };
          };
          tools = {
            devkit.android.adb.enable = true;
            twindesk.enable = true;
          };
        };
      })
    ];
  };
}
