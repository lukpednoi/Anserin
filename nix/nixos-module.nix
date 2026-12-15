{ self }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.anserin;
  system = pkgs.stdenv.hostPlatform.system;
in
{
  options.programs.anserin = {
    enable = lib.mkEnableOption "Anserin desktop shell for Hyprland";

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${system}.anserin;
      defaultText = lib.literalExpression "inputs.anserin.packages.\${pkgs.stdenv.hostPlatform.system}.anserin";
      description = "The Anserin package to install.";
    };

    extraPackages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      example = lib.literalExpression "with pkgs; [ pavucontrol nautilus ]";
      description = "Additional desktop packages to install alongside Anserin.";
    };

    configureDesktopServices = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Enable supporting system services Anserin talks to (polkit, UPower,
        power-profiles-daemon, D-Bus) and install Adwaita fonts using mkDefault.
      '';
    };

    sddm = {
      enable = lib.mkEnableOption "Anserin SDDM login theme";

      theme = lib.mkOption {
        type = lib.types.enum [
          "material-you"
          "material-you-new"
          "win11-powershell"
        ];
        default = "material-you-new";
        description = "Which Anserin SDDM login theme to activate.";
      };

      package = lib.mkOption {
        type = lib.types.package;
        default = self.packages.${system}.sddm-themes;
        defaultText = lib.literalExpression "inputs.anserin.packages.\${pkgs.stdenv.hostPlatform.system}.sddm-themes";
        description = "Package providing Anserin's SDDM themes.";
      };
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        environment.systemPackages = [ cfg.package ] ++ cfg.extraPackages;
      }

      (lib.mkIf cfg.configureDesktopServices {
        security.polkit.enable = lib.mkDefault true;
        services.dbus.enable = lib.mkDefault true;
        services.upower.enable = lib.mkDefault true;
        services.power-profiles-daemon.enable = lib.mkDefault true;
        fonts.packages = [ pkgs.adwaita-fonts ];
      })

      (lib.mkIf cfg.sddm.enable {
        services.displayManager.sddm = {
          enable = lib.mkDefault true;
          theme = cfg.sddm.theme;
          extraPackages = [
            cfg.sddm.package
            pkgs.qt6.qt5compat
            pkgs.qt6.qtdeclarative
            pkgs.qt6.qtsvg
          ];
        };
        environment.systemPackages = [ cfg.sddm.package ];
      })
    ]
  );
}
