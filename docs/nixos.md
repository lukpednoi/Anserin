# Installing Anserin on NixOS

Anserin provides a Nix flake with:

- `packages.<system>.default` (`anserin`) — pre-compiles all native C++ components (`anserin-core`, `anserin-wallpaper`, `libanserincore.so`, `libanserinvideo.so`, `anserin-audio`) and wraps `anserin` / `anserind` with Quickshell, Qt 6 QML modules, Python packages, and runtime tools.
- `packages.<system>.sddm-themes` — Anserin's SDDM themes (`material-you`, `material-you-new`, `win11-powershell`).
- `nixosModules.default` — system-level installation, supporting desktop services, and optional declarative SDDM theme setup.
- `homeManagerModules.default` — user-level installation, Hyprland integration, and declarative settings overlay.

> Anserin targets **Hyprland 0.56 or newer** (`nixos-unstable` ships Hyprland 0.57+ and Quickshell 0.3.2+).

---

## 1. Add the flake input

In your `flake.nix`:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    anserin = {
      url = "github:lukpednoi/Anserin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
}
```

---

## 2. NixOS module (system packages, services, optional SDDM)

Import `inputs.anserin.nixosModules.default` in your NixOS configuration:

```nix
{ inputs, pkgs, ... }:
{
  imports = [
    inputs.anserin.nixosModules.default
  ];

  programs.hyprland.enable = true;

  programs.anserin = {
    enable = true;

    # Optional extra desktop apps
    extraPackages = with pkgs; [
      pavucontrol
      nautilus
    ];

    # Optional: enable one of Anserin's SDDM login themes declaratively
    sddm = {
      enable = false;
      theme = "material-you-new"; # "material-you" | "material-you-new" | "win11-powershell"
    };
  };
}
```

---

## 3. Home Manager module (Hyprland integration & settings)

Import `inputs.anserin.homeManagerModules.default` in your `home.nix`:

```nix
{ inputs, ... }:
{
  imports = [
    inputs.anserin.homeManagerModules.default
  ];

  programs.anserin = {
    enable = true;

    # Hyprland integration mode:
    # - "lua" (default): writes ~/.config/hypr/anserin.lua for Hyprland 0.56+ Lua configs
    # - "conf": appends exec-once to wayland.windowManager.hyprland.extraConfig
    # - "systemd": defines anserin.service bound to graphical-session.target
    hyprland = {
      enable = true;
      mode = "lua";
      autoStart = true;
    };

    # Optional: keys merged into ~/.config/anserin/settings.json
    settings = {
      bar.position = "top";
      theme.activePreset = "Matugen";
    };

    # Keep settings.json writable so in-app Settings changes still persist (default: true).
    # Set to false for a strictly read-only Nix store symlink.
    mutableSettings = true;
  };
}
```

### Connecting `hyprland.lua` (when `hyprland.mode = "lua"`)

Add this line to `~/.config/hypr/hyprland.lua`:

```lua
pcall(dofile, os.getenv("HOME") .. "/.config/hypr/anserin.lua")
```

This enables Anserin's terminal appearance, Scrollable Tiling, Infinite Desktop, keybind integration, and automatic login startup.

---

## 4. Quick test without installing

From inside a running Hyprland session (if you already have another Anserin instance running, stop it first with `anserin -end` — Hyprland and your windows stay open):

```bash
nix run github:lukpednoi/Anserin -- -start
```

Stop it again (Hyprland and your windows stay open):

```bash
nix run github:lukpednoi/Anserin -- -end
```

---

## 5. Updating

On NixOS, `anserin -up` is disabled because the package lives in `/nix/store`. Update through your flake instead:

```bash
nix flake update anserin
sudo nixos-rebuild switch --flake .
```

---

## 6. Non-NixOS distros (Arch / EndeavourOS with Nix)

The flake officially targets **NixOS**, where `/run/opengl-driver` exposes Mesa / OpenGL libraries to Nix-built Qt 6 and Quickshell automatically.

If you run `nix run github:lukpednoi/Anserin -- -start` on a non-NixOS distribution (such as Arch Linux or EndeavourOS), Quickshell may fail on startup with `FATAL: Failed to initialize graphics backend for OpenGL.` because binaries built against Nix's glibc cannot load host Mesa drivers directly. Wrap the launch with [`nixGL`](https://github.com/nix-community/nixGL) if you specifically want to test the Nix package on a non-NixOS host, or use the native Arch installer instead.
