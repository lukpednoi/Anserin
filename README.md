<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/readme/logo-dark.svg" />
    <img src="docs/readme/logo-light.svg" width="96" alt="Anserin Shell logo" />
  </picture>
</p>

<h1 align="center">Anserin Shell</h1>

<p align="center">
  <img src="https://img.shields.io/badge/version-v0.3.2-4dabf7" alt="version v0.3.2" />
  <img src="https://img.shields.io/badge/Hyprland-0.56%2B-38bdf8" alt="Hyprland 0.56+" />
  <img src="https://img.shields.io/badge/Quickshell-Qt%206-51cf66" alt="Quickshell Qt 6" />
  <img src="https://img.shields.io/badge/Arch%20Linux-supported-1793d1" alt="Arch Linux supported" />
  <img src="https://img.shields.io/badge/license-AGPL--3.0-f59f00" alt="license AGPL-3.0" />
</p>

<p align="center"><a href="#preview">Preview</a> · <a href="#install">Install</a> · <a href="#usage">Usage</a> · <a href="#wallpapers">Wallpapers</a> · <a href="#my-team">Team</a> · <a href="#team-workflow">Workflow</a></p>

---

<table><tr><td><img src="docs/readme/duck-1.png" width="72" alt="Call Duck guide" /></td><td>Quack! I'm the Call Duck living on your desktop. Scroll down and I'll show you around Anserin.</td></tr></table>

## Preview

<table>
  <tr>
    <td width="50%"><a href="docs/preview/1-duck-space-lock.mp4"><img src="docs/preview/1-duck-space-lock.webp" alt="Duck space lock screen. Open for the full video." /></a></td>
    <td width="50%"><img src="docs/preview/2-music-panel-user-pet.jpg" alt="Music bar, the left panel and the desktop duck" /></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/preview/3-network-gargantua.jpg" alt="Left panel: Wi-Fi around a black hole" /></td>
    <td width="50%"><img src="docs/preview/4-system-bubble.jpg" alt="Left panel: system monitor in Bubble style" /></td>
  </tr>
</table>

<details>
<summary>More screenshots — Claude Code, Edit widget, Updates &amp; Edit panel</summary>

<table>
  <tr>
    <td width="50%"><img src="docs/preview/5-claude-code.jpg" alt="Claude Code panel" /></td>
    <td width="50%"><img src="docs/preview/6-open-redactor.jpg" alt="Edit widget with eyes and clock widgets" /></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/preview/7-updates.jpg" alt="Control Center update page with system widgets" /></td>
    <td width="50%"><img src="docs/preview/8-edit-panel-style.jpg" alt="Edit panel: styles and live preview" /></td>
  </tr>
</table>
</details>

## How heavy is it?

Measured on Arch Linux with Hyprland (`eDP-1`, 60 fps `threaded` render loop):

| State | Usage |
| --- | --- |
| **Anserin idle** | **~377 MB PSS** after a fresh start or reload (all Anserin processes)|
| **Closed panels (60 s idle)** | Unloads hidden panels, clears image/QML caches, and releases hidden GPU resources automatically |
| **Reload shell** | Clean restart without locking the screen. Measured: ~511 MB after about an hour of use, back to ~377-469 MB after reload |

Anserin only runs what is on screen. Close a panel or page and its timers, polling, processes, and memory are given back.

## What it runs on

**Hyprland 0.56 or newer only, for now.**

| Distro | Support |
| --- | --- |
| **Arch Linux** | The installer sets up everything. Anserin is built and tested on Arch. |
| **Arch-based** (EndeavourOS, CachyOS, Manjaro…) | Same as Arch. |
| **NixOS** | Supported via Nix Flake (package, NixOS module, Home Manager module). See [docs/nixos.md](docs/nixos.md). |
| **Anything else** | Not supported yet. Install the packages listed at the top of `install/install.sh` yourself and the installer will verify them and carry on. |

## Install

<table><tr><td><img src="docs/readme/duck-2.png" width="100" alt="Call Duck sitting beside a laptop" /></td><td>Running Arch? One line sets everything up — don't worry, it asks before installing packages and backs up your Hyprland config first.</td></tr></table>

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/lukpednoi/Anserin/main/install/install.sh)
```

Manual clone:

```bash
git clone https://github.com/lukpednoi/Anserin.git ~/.local/share/anserin
bash ~/.local/share/anserin/install/install.sh
```

**NixOS (Flakes):** See **[docs/nixos.md](docs/nixos.md)** for the NixOS and Home Manager module setup.

## Usage

<table><tr><td><img src="docs/readme/duck-3.png" width="100" alt="Call Duck wearing glasses with books" /></td><td>Keep these 5 commands handy — closing Anserin leaves Hyprland and all your open windows untouched.</td></tr></table>

| Command | What it does |
| --- | --- |
| `anserin -start` | Start Anserin in Hyprland |
| `anserin -end` | Close Anserin (Hyprland and your windows stay open) |
| `anserin reload` | Cleanly restart Anserin without locking the screen |
| `anserin -up` | Update to the latest release (keeps all your settings) |
| `anserin -ver` | Show the installed version |

Anserin also starts automatically when you log in to Hyprland.

## Wallpapers

<table><tr><td><img src="docs/readme/duck-4.png" width="72" alt="Call Duck with a camera" /></td><td>Need fresh walls? Grab my starter pack of still and video wallpapers from <b><a href="https://github.com/lukpednoi/Anserin-Wallpapers">Anserin-Wallpapers</a></b> and drop what you like into <code>~/Pictures/Wallpapers</code>.</td></tr></table>

## Uninstall

```bash
bash ~/.local/share/anserin/install/uninstall.sh
```

Shows everything it will remove and asks first. Your Hyprland config backup and installed packages stay untouched.

## License and credits

AGPL-3.0, same as Serpantinum. See [LICENSE.md](LICENSE.md).

Where everything comes from and what was changed: **[CREDITS.md](CREDITS.md)**

<sub>Forked from <a href="https://github.com/ilyamiro/serpantinum"><b>ilyamiro/serpantinum</b></a> by <a href="https://github.com/ilyamiro">ilyamiro</a>. Thank you for building it and keeping it open.</sub>

## My Team

<table>
  <tr>
    <td align="center"><a href="https://github.com/lukpednoi"><img src="docs/made-by/lukpednoi.png" width="56" alt="lukpednoi" /></a><br /><a href="https://github.com/lukpednoi"><b>lukpednoi</b></a></td>
    <td align="center"><img src="docs/made-by/claude.png" width="56" alt="Claude" /><br /><b>Claude</b><br /><code>Opus 5.5 High</code></td>
    <td align="center"><img src="docs/made-by/antigravity.png" width="56" alt="Antigravity" /><br /><b>Antigravity</b><br /><code>Neon High</code></td>
  </tr>
</table>
