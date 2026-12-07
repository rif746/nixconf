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
              jetbrains = {
                enable = true;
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

      ({ ... }: {
        networking.hostName = "ideacentre-aio";
        system.stateVersion = "26.05";

        nixos = {
          lowspec.enable = true;
          desktop.cinnamon.enable = true;
          services = {
            webserver.enable = true;
            vnc = {
              enable = true;
              backend = "xvnc";
              resolution = "1920x1080";
              sessionCommand = "cinnamon-session";
            };
            ssh = {
              enable = true;
              passwordAuth.enable = true;
            };
            cloudflared = {
              enable = true;
              tunnels."5b502a52-c6dc-484e-a5ba-d0f508344705" = {
                credentialsFile = "/etc/secrets/cloudflared-tunnel.json";
                warpRouting.enable = true;
                default = "http_status:404";
                ingress = {
                  "ideacenter.syarifubaidillah.my.id" = "ssh://localhost:22";
                };
              };
            };
          };
          tools = {
            devkit.adb.enable = true;
            twindesk.enable = true;
          };
        };
      })
    ];
  };
}
