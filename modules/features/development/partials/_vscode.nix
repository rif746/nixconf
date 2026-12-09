{ cfg }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  materialPalenightTheme = pkgs.vscode-utils.buildVscodeExtension rec {
    name = "daniel-material-palenight-theme";
    vscodeExtUniqueId = "daniel-duc.daniel-material-palenight-theme";
    vscodeExtPublisher = "daniel-duc";
    vscodeExtName = "daniel-material-palenight-theme";
    version = "1.3.0";
    src = pkgs.fetchurl {
      url = "https://open-vsx.org/api/${vscodeExtPublisher}/${vscodeExtName}/${version}/file/${vscodeExtUniqueId}-${version}.vsix";
      sha256 = "01zliznm8xp1d2xm0580a8g4j46ygjf0l2xnidplnrmlyazk830a";
    };
  };

  defaultUiExtensions =
    (with pkgs.vscode-extensions; [
      pkief.material-icon-theme
      pkief.material-product-icons
    ])
    ++ [
      materialPalenightTheme
    ];
in
{
  config = lib.mkIf cfg.enable {
    programs.vscodium = {
      enable = true;
      profiles.default = {
        enableMcpIntegration = false;
        extensions = defaultUiExtensions ++ cfg.extensions;
        userSettings = {
          "editor.formatOnSave" = true;
          "workbench.productIconTheme" = "material-product-icons";
          "workbench.colorTheme" = "Material Palenight Theme";
          "workbench.iconTheme" = "material-icon-theme";
          "window.newWindowProfile" = "Default";
        };
      };
    };
  };
}
