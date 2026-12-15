{
  description = "Anserin — Quickshell desktop shell for Hyprland";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAllSystems (pkgs: rec {
        anserin = pkgs.callPackage ./nix/package.nix { };
        sddm-themes = pkgs.callPackage ./nix/sddm-themes.nix { };
        default = anserin;
      });

      overlays.default = final: prev: {
        anserin = final.callPackage ./nix/package.nix { };
        anserin-sddm-themes = final.callPackage ./nix/sddm-themes.nix { };
      };

      nixosModules = rec {
        anserin = import ./nix/nixos-module.nix { inherit self; };
        default = anserin;
      };

      homeManagerModules = rec {
        anserin = import ./nix/home-module.nix { inherit self; };
        default = anserin;
      };

      devShells = forAllSystems (
        pkgs:
        let
          pythonEnv = pkgs.python3.withPackages (
            ps: with ps; [
              pygobject3
              psutil
              pillow
              jeepney
              websockets
            ]
          );
        in
        {
          default = pkgs.mkShell {
            packages = with pkgs; [
              quickshell
              cmake
              pkg-config
              wayland-scanner
              pipewire
              libsndfile
              wayland
              systemdLibs
              glib
              gobject-introspection
              pythonEnv
              qt6.qtbase
              qt6.qtdeclarative
              qt6.qtwayland
              qt6.qtmultimedia
              qt6.qt5compat
              qt6.qtwebsockets
              qt6.qtsvg
              qt6.qtshadertools
              qt6.qtimageformats
              jq
              socat
              matugen
            ];
            shellHook = ''
              export QML2_IMPORT_PATH="${pkgs.quickshell}/${pkgs.qt6.qtbase.qtQmlPrefix}:${pkgs.qt6.qtdeclarative}/${pkgs.qt6.qtbase.qtQmlPrefix}:''${QML2_IMPORT_PATH:-}"
              export QML_IMPORT_PATH="$QML2_IMPORT_PATH"
              export NIXPKGS_QT6_QML_IMPORT_PATH="$QML2_IMPORT_PATH"
              export GI_TYPELIB_PATH="${pkgs.glib.out}/lib/girepository-1.0:${pkgs.gobject-introspection}/lib/girepository-1.0:''${GI_TYPELIB_PATH:-}"
            '';
          };
        }
      );

      checks = forAllSystems (pkgs: {
        package = self.packages.${pkgs.stdenv.hostPlatform.system}.anserin;
        sddm-themes = self.packages.${pkgs.stdenv.hostPlatform.system}.sddm-themes;
      });
    };
}
