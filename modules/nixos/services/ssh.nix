{ ... }:
{
  flake.nixosModules.services-ssh =
    {
      config,
      lib,
      pkgs,
      user,
      ...
    }:
    let
      cfg = config.nixos.services.ssh;

      renderHost =
        alias: hostCfg:
        lib.concatStringsSep "\n" (
          [
            "Host ${alias}"
            "  HostName ${hostCfg.hostname}"
          ]
          ++ lib.optional (hostCfg.user != null) "  User ${hostCfg.user}"
          ++ lib.optional (hostCfg.port != null) "  Port ${toString hostCfg.port}"
          ++ lib.optional (hostCfg.identityFile != null) "  IdentityFile ${hostCfg.identityFile}"
          ++ lib.optional (hostCfg.extraConfig != "") hostCfg.extraConfig
        );

      renderedHosts = lib.concatStringsSep "\n\n" (lib.mapAttrsToList renderHost cfg.hosts);
    in
    {
      options.nixos.services.ssh = {
        enable = lib.mkEnableOption "OpenSSH Server and Client Configuration";

        passwordAuth.enable = lib.mkEnableOption "Password authentication for SSH";

        trustedCA = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Trusted CA Keys";
        };

        allowedUsers = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ user.name ];
          description = "Users permitted to log in via SSH";
        };

        authorizedKeys = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Public SSH keys authorized for allowedUsers";
        };

        hosts = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                hostname = lib.mkOption {
                  type = lib.types.str;
                  description = "Target hostname or IP address";
                };
                user = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = "SSH login username";
                };
                port = lib.mkOption {
                  type = lib.types.nullOr lib.types.port;
                  default = null;
                  description = "SSH port number";
                };
                identityFile = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = "Path to private key (optional)";
                };
                extraConfig = lib.mkOption {
                  type = lib.types.lines;
                  default = "";
                  description = "Additional OpenSSH directives for this host";
                };
              };
            }
          );
          default = { };
          description = "Host aliases compiled into /etc/ssh/ssh_config";
        };
      };

      config = lib.mkIf cfg.enable {
        programs.ssh.extraConfig = lib.concatStringsSep "\n\n" (
          lib.optional (renderedHosts != "") renderedHosts
          ++ [
            ''
              Host *
                AddKeysToAgent yes
                ServerAliveInterval 60
                ServerAliveCountMax 3
                Compression yes
                HashKnownHosts yes
            ''
          ]
        );

        environment.etc."ssh/trusted-ca.pub" = {
          text = lib.concatLines (lib.unique (map lib.trim cfg.trustedCA));
          mode = "0644";
        };

        services.openssh = {
          enable = true;
          ports = [ 22 ];
          openFirewall = true;

          settings = {
            PermitRootLogin = "no";
            PasswordAuthentication = cfg.passwordAuth.enable;
            KbdInteractiveAuthentication = cfg.passwordAuth.enable;
            AllowUsers = cfg.allowedUsers;
            X11Forwarding = false;
            PubkeyAuthentication = true;
            TrustedUserCAKeys = "/etc/ssh/trusted-ca.pub";
            Macs = [
              "hmac-sha2-512-etm@openssh.com"
              "hmac-sha2-256-etm@openssh.com"
              "umac-128-etm@openssh.com"
              "hmac-sha2-256"
              "hmac-sha2-512"
            ];
          };
        };

        users.users = lib.genAttrs cfg.allowedUsers (_: {
          openssh.authorizedKeys.keys = cfg.authorizedKeys;
        });
      };
    };
}
