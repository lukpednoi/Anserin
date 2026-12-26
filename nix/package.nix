{
  lib,
  stdenv,
  cmake,
  pkg-config,
  wayland-scanner,
  makeWrapper,
  gobject-introspection,
  glib,
  qt6,
  quickshell,
  pipewire,
  wireplumber,
  libsndfile,
  wayland,
  systemdLibs,
  python3,
  bash,
  coreutils,
  findutils,
  gnugrep,
  gnused,
  gawk,
  procps,
  util-linux,
  matugen,
  cava,
  fastfetch,
  kitty,
  pulseaudio,
  pamixer,
  alsa-utils,
  playerctl,
  networkmanager,
  iw,
  bluez,
  power-profiles-daemon,
  brightnessctl,
  ddcutil,
  acpi,
  lm_sensors,
  wl-clipboard,
  cliphist,
  grim,
  slurp,
  satty,
  wf-recorder,
  gpu-screen-recorder,
  wmctrl,
  zbar,
  wl-gammarelay-rs,
  jq,
  socat,
  inotify-tools,
  fd,
  ripgrep,
  bc,
  file,
  psmisc,
  curl,
  wget,
  unzip,
  git,
  imagemagick,
  ffmpeg,
  libnotify,
  extraRuntimeDeps ? [ ],
  withGpuScreenRecorder ? true,
}:
let
  version = lib.strings.trim (builtins.readFile ../version.txt);

  pythonEnv = python3.withPackages (
    ps: with ps; [
      pygobject3
      psutil
      pillow
      jeepney
      websockets
    ]
  );

  # Prefixed to PATH so Anserin always runs with its matching Qt6 Quickshell
  # and Python environment (psutil, pygobject3, pillow, jeepney, websockets).
  coreRuntimeDeps = [
    quickshell
    pythonEnv
  ];

  # Suffixed to PATH so user/system binaries (e.g. hyprctl, wrappers, customized tools)
  # stay preferred while guaranteeing every helper Anserin invokes is present.
  fallbackRuntimeDeps = [
    bash
    coreutils
    findutils
    gnugrep
    gnused
    gawk
    procps
    util-linux
    matugen
    cava
    fastfetch
    kitty
    pipewire
    wireplumber
    pulseaudio
    pamixer
    alsa-utils
    playerctl
    networkmanager
    iw
    bluez
    power-profiles-daemon
    brightnessctl
    ddcutil
    acpi
    lm_sensors
    wl-clipboard
    cliphist
    grim
    slurp
    satty
    wf-recorder
    wmctrl
    zbar
    wl-gammarelay-rs
    jq
    socat
    inotify-tools
    fd
    ripgrep
    bc
    file
    psmisc
    curl
    wget
    unzip
    git
    imagemagick
    ffmpeg
    libnotify
  ]
  ++ lib.optionals withGpuScreenRecorder [ gpu-screen-recorder ]
  ++ extraRuntimeDeps;
in
stdenv.mkDerivation {
  pname = "anserin";
  inherit version;

  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../bin
      ../config
      ../docs/updates
      ../scripts/swap-shell.py
      ../src
      ../updates
      ../version.txt
    ];
  };

  dontUseCmakeConfigure = true;
  dontUseCmakeBuildDir = true;
  dontWrapQtApps = true;

  nativeBuildInputs = [
    cmake
    pkg-config
    wayland-scanner
    makeWrapper
    qt6.wrapQtAppsHook
    gobject-introspection
  ];

  buildInputs = [
    bash
    pythonEnv
    glib
    quickshell
    qt6.qtbase
    qt6.qtdeclarative
    qt6.qtwayland
    qt6.qtmultimedia
    qt6.qt5compat
    qt6.qtwebsockets
    qt6.qtsvg
    qt6.qtshadertools
    qt6.qtimageformats
    pipewire
    libsndfile
    wayland
    systemdLibs
  ];

  buildPhase = ''
    runHook preBuild

    # Ensure native binaries are always compiled fresh against Nix's Qt6/PipeWire
    rm -f src/quickshell/native/audio/anserin-audio src/quickshell/native/video/libanserinvideo.so

    # 1. Native core: libanserincore.so (SfxEngine), anserin-core, anserin-wallpaper
    cmake -S src/quickshell/native/core -B _build-core -DCMAKE_BUILD_TYPE=Release
    cmake --build _build-core --parallel "$NIX_BUILD_CORES"

    # 2. Native video mirror plugin: outputs libanserinvideo.so into src/quickshell/native/video/
    cmake -S src/quickshell/native/video -B _build-video -DCMAKE_BUILD_TYPE=Release
    cmake --build _build-video --parallel "$NIX_BUILD_CORES"

    # 3. Native audio processor (PipeWire DSP + visualizer)
    make -C src/quickshell/native/audio -j "$NIX_BUILD_CORES" \
      OUT=anserin-audio CXX="$CXX" PKG_CONFIG="$PKG_CONFIG"

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p \
      "$out/share/anserin" \
      "$out/share/anserin/docs" \
      "$out/share/anserin/libexec/core/bin" \
      "$out/share/anserin/libexec/core/module" \
      "$out/bin"

    cp -a bin config scripts src updates version.txt "$out/share/anserin/"
    cp -a docs/updates "$out/share/anserin/docs/"
    find "$out/share/anserin" -type d -name '__pycache__' -exec rm -rf {} +

    install -m 755 _build-core/bin/anserin-core "$out/share/anserin/libexec/core/bin/anserin-core"
    install -m 755 _build-core/bin/anserin-wallpaper "$out/share/anserin/libexec/core/bin/anserin-wallpaper"
    install -m 755 _build-core/module/libanserincore.so "$out/share/anserin/libexec/core/module/libanserincore.so"
    install -m 644 _build-core/module/qmldir "$out/share/anserin/libexec/core/module/qmldir"

    # Verify all prebuilt native artifacts and metadata exist
    test -x "$out/share/anserin/libexec/core/bin/anserin-core"
    test -x "$out/share/anserin/libexec/core/bin/anserin-wallpaper"
    test -f "$out/share/anserin/libexec/core/module/libanserincore.so"
    test -f "$out/share/anserin/src/quickshell/native/video/libanserinvideo.so"
    test -x "$out/share/anserin/src/quickshell/native/audio/anserin-audio"
    test -r "$out/share/anserin/src/version.txt"
    test -d "$out/share/anserin/docs/updates"

    ln -s ../share/anserin/bin/anserin "$out/bin/anserin"
    ln -s ../share/anserin/bin/anserind "$out/bin/anserind"

    runHook postInstall
  '';

  postFixup = ''
    wrapQtApp "$out/share/anserin/libexec/core/bin/anserin-wallpaper"

    for prog in "$out/share/anserin/bin/anserin" "$out/share/anserin/bin/anserind"; do
      wrapQtApp "$prog" \
        --prefix PATH : "${lib.makeBinPath coreRuntimeDeps}" \
        --suffix PATH : "${lib.makeBinPath fallbackRuntimeDeps}" \
        --prefix QML2_IMPORT_PATH : "${quickshell}/${qt6.qtbase.qtQmlPrefix}" \
        --prefix QML_IMPORT_PATH : "${quickshell}/${qt6.qtbase.qtQmlPrefix}" \
        --prefix GI_TYPELIB_PATH : "${glib.out}/lib/girepository-1.0:${gobject-introspection}/lib/girepository-1.0"
    done
  '';

  meta = {
    description = "Quickshell desktop shell for Hyprland";
    homepage = "https://github.com/lukpednoi/Anserin";
    license = lib.licenses.agpl3Only;
    platforms = lib.platforms.linux;
    mainProgram = "anserin";
  };
}
