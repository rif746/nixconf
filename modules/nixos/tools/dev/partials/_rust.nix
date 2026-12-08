{ user, cfg }:
{ lib, pkgs, ... }:
{
  config = lib.mkIf cfg.rust.enable {
    environment = {
      systemPackages = with pkgs; [
        rustc
        cargo
        rust-analyzer
        clippy
        rustfmt

        # Linker & build-deps dasar yang wajib ada di NixOS saat cargo build
        gcc
        pkg-config
        openssl.dev
      ];

      sessionVariables = {
        CARGO_HOME = "/home/${user.name}/.config/cargo";
        RUSTUP_HOME = "/home/${user.name}/.config/rustup";
        RUST_SRC_PATH = "${pkgs.rustPlatform.rustLibSrc}";
        PATH = [
          "/home/${user.name}/.config/cargo/bin"
        ];
      };
    };
  };
}
