#!/usr/bin/env python3
"""Anserin's Hyprland shortcuts, made from the user's own binds.

Reads `hyprctl binds -j`, gives each Anserin shortcut the key picked in Control -> Keybind, else its key (SUPER + K)
when nothing of the user's uses it, else SUPER + ALT + K, else skips it. Writes ~/.config/anserin/hyprland/keybinds.lua (loaded by
config/terminal/desktop-profile.lua) and ~/.local/state/anserin/keybinds.json,
then reloads Hyprland only when the shortcuts changed. Our own binds carry the description prefix TAG, so they never
block themselves.

Also writes ~/.config/anserin/hyprland/close-keys: the keys the user closes windows with (their hyprland.lua binds of
hl.dsp.window.close(), on the keys Control -> Keybind moved them to), one per line. desktop-profile.lua makes those
keys close the Claude Code panel instead while the pointer is over it.
"""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys

TAG = 'Anserin key: '
MODS = {'SHIFT': 1, 'CAPS': 2, 'CTRL': 4, 'CONTROL': 4, 'ALT': 8, 'MOD2': 16, 'MOD3': 32, 'SUPER': 64, 'MOD5': 128}
ANSERIN = str(Path(__file__).resolve().parent.parent.parent / 'bin' / 'anserin')

# (id, label, icon, preferred keys, fallback keys, anserin arguments). Optional shortcuts leave preferred/fallback
# empty so nothing is bound until the user assigns keys in Control -> Keybind.
SHORTCUTS = [
    ('clipboard', 'Clipboard', '󰅌', 'SUPER + V', 'SUPER + ALT + V', ['msg', 'toggle', 'clipboard']),
    ('control', 'Control Center', '󰒓', 'SUPER + H', 'SUPER + ALT + H', ['msg', 'toggle', 'guide']),
    ('lock', 'Lock screen', '󰌾', 'SUPER + L', 'SUPER + ALT + L', ['lock']),
    ('screenshot', 'Screenshot', '󰹑', 'Print', 'SUPER + ALT + S', ['screenshot']),
    ('wallpaper', 'Wallpaper', '󰸉', '', '', ['msg', 'toggle', 'wallpaper']),
    ('left-panel', 'Left panel', '󰘢', '', '', ['msg', 'toggle', 'blankpanel']),
    ('right-panel', 'Right panel', '󰘣', '', '', ['msg', 'toggle', 'controlcenter']),
    ('ai-panel', 'AI panel', '󰚩', '', '', ['ipc', 'call', 'claude', 'toggle']),
]


def parse(keys):
    """'SUPER + ALT + D' -> (72, 'd')."""
    parts = [p.strip() for p in keys.split('+') if p.strip()]
    mask = 0
    for part in parts[:-1]:
        mask |= MODS[part.upper()]
    return mask, parts[-1].lower()


def taken_keys():
    out = subprocess.run(['hyprctl', 'binds', '-j'], capture_output=True, text=True, timeout=10, check=True).stdout
    taken = set()
    for bind in json.loads(out):
        if (bind.get('description') or '').startswith(TAG) or bind.get('submap'):
            continue
        taken.add((int(bind.get('modmask', 0)), str(bind.get('key', '')).lower()))
    return taken


def picked():
    """Keys the user picked in Control -> Keybind (src/scripts/user-keybinds.py), by shortcut id."""
    try:
        data = json.loads((Path.home() / '.config' / 'anserin' / 'hyprland' / 'keybind-choices.json').read_text())
        return {k: v for k, v in (data.get('anserin') or {}).items() if isinstance(v, str)}
    except (OSError, ValueError, AttributeError):
        return {}


def choose(taken, mine=None):
    mine = mine or {}
    chosen = []
    for ident, label, icon, first, second, args in SHORTCUTS:
        picked_val = mine.get(ident)
        if isinstance(picked_val, str) and picked_val.strip().lower() == 'none':
            chosen.append({'id': ident, 'label': label, 'icon': icon, 'keys': '', 'wanted': 'none', 'args': args})
            continue
        wanted = [k for k in (picked_val, first, second) if k]
        keys = ''
        for k in wanted:
            try:
                if parse(k) not in taken:
                    keys = k
                    break
            except KeyError:
                continue
        if keys:
            taken.add(parse(keys))
        chosen.append({'id': ident, 'label': label, 'icon': icon, 'keys': keys, 'wanted': picked_val or first,
                       'args': args})
    return chosen


def close_keys():
    """The keys of the user's own close-window binds, read from their hyprland.lua (not from Hyprland, where the
    wrapper from desktop-profile.lua has replaced them); [] when the config cannot be read."""
    spec = importlib.util.spec_from_file_location('user_keybinds', Path(__file__).resolve().parent / 'user-keybinds.py')
    uk = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(uk)
    records, _ = uk.read_config()
    moved = uk.load_choices().get('user') or {}
    keys = []
    for rec in records or []:
        if rec.get('submap') or not rec.get('enabled', True) or rec.get('action') != 'hl.dsp.window.close()':
            continue
        override = moved.get(uk.ident(rec['keys']))
        if isinstance(override, str) and override.strip().lower() == 'none':
            continue
        try:
            shown = uk.pretty(override or rec['keys'])
        except (ValueError, KeyError):
            continue
        if shown not in keys:
            keys.append(shown)
    return keys


def lua(chosen):
    lines = ['-- Written by Anserin (src/scripts/hypr-keybinds.py) from your own binds; changes here are replaced.']
    for item in chosen:
        if not item['keys']:
            continue
        command = ' '.join("'" + a.replace("'", "'\\''") + "'" for a in [ANSERIN] + item['args'])
        lines.append('hl.bind(%s, hl.dsp.exec_cmd(%s), { description = %s })' % (
            json.dumps(item['keys']), json.dumps(command), json.dumps(TAG + item['label'])))
    return '\n'.join(lines) + '\n'


def write_if_changed(path, text):
    if path.exists() and path.read_text() == text:
        return False
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + '.tmp')
    tmp.write_text(text)
    tmp.replace(path)
    return True


def main():
    if not os.environ.get('HYPRLAND_INSTANCE_SIGNATURE'):
        return 0
    home = Path.home()
    # the same places the shell and desktop-profile.lua use
    config = home / '.config' / 'anserin' / 'hyprland' / 'keybinds.lua'
    state = Path(os.environ.get('QS_STATE_DIR') or home / '.local' / 'state' / 'anserin') / 'keybinds.json'
    chosen = choose(taken_keys(), picked())
    changed = write_if_changed(config, lua(chosen))
    try:
        closing = close_keys()
    except Exception as error:  # never let this stop the shortcuts above
        print(f'hypr-keybinds: close keys: {error}', file=sys.stderr)
        closing = []
    changed = write_if_changed(config.with_name('close-keys'), ''.join(k + '\n' for k in closing)) or changed
    write_if_changed(state, json.dumps([{k: v for k, v in c.items() if k != 'args'} for c in chosen], indent=1) + '\n')
    if changed:
        result = subprocess.run(['hyprctl', 'reload', 'config-only'], capture_output=True, text=True, timeout=10)
        if result.returncode:
            print('hypr-keybinds: Hyprland reload failed: ' + (result.stderr or result.stdout).strip(), file=sys.stderr)
            return 1
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except (OSError, subprocess.SubprocessError, ValueError, KeyError) as error:
        print(f'hypr-keybinds: {error}', file=sys.stderr)
        sys.exit(1)
