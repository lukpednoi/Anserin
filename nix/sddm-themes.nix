{
  lib,
  stdenvNoCC,
}:
let
  version = lib.strings.trim (builtins.readFile ../version.txt);
in
stdenvNoCC.mkDerivation {
  pname = "anserin-sddm-themes";
  inherit version;

  src = lib.fileset.toSource {
    root = ../.;
    fileset = ../config/sddm/themes;
  };

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/share/sddm/themes"
    cp -a config/sddm/themes/material-you "$out/share/sddm/themes/"
    cp -a config/sddm/themes/material-you-new "$out/share/sddm/themes/"
    cp -a config/sddm/themes/win11-powershell "$out/share/sddm/themes/"

    runHook postInstall
  '';

  meta = {
    description = "SDDM login themes bundled with Anserin";
    homepage = "https://github.com/lukpednoi/Anserin";
    license = lib.licenses.agpl3Only;
    platforms = lib.platforms.linux;
  };
}
