{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";

    flake-parts.url = "github:hercules-ci/flake-parts";
    import-tree.url = "github:vic/import-tree";

    wrapper-modules.url = "github:nix-community/nix-wrapper-modules";
    home-manager.url = "github:nix-community/home-manager/release-26.11";
    llm-agents.url = "github:numtide/llm-agents.nix";
    stylix.url = "github:nix-community/stylix/release-26.11";
    nixvim.url = "github:nix-community/nixvim/nixos-26.11";
    rif-nixvim.url = "gitlab:rif746/nixvim";
    twindesk.url = "github:InukaAsith/TwinDesk";

    plasma-manager = {
      url = "github:nix-community/plasma-manager";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
  };
  outputs =
    inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        # Register flake.homeModules support with flake-parts
        inputs.home-manager.flakeModules.home-manager

        # Auto-import folder modules
        (inputs.import-tree ./modules)
      ];
    };
}
