#!/usr/bin/env python3
"""Control -> Keybind: every shortcut on this machine, and moving them to other keys.

  user-keybinds.py list                          JSON for the page
  user-keybinds.py set-user <id> <keys>          move one of the user's own binds (id = its original keys; 'none' disables)
  user-keybinds.py clear-user <id>               unbind one of the user's own binds without editing hyprland.lua
  user-keybinds.py reset-user <id>               put it back on its original keys
  user-keybinds.py set-anserin <id> <keys>       Anserin's own shortcut ('none' disables)
  user-keybinds.py clear-anserin <id>            unbind an Anserin shortcut
  user-keybinds.py reset-anserin <id>

The user's binds are read from their Hyprland Lua config by hypr-binds-read.lua (it records every hl.bind without
running anything), so each action can be bound again as it is. Their config is never edited: a moved bind is unbound
and bound on the new key in ~/.config/anserin/hyprland/user-keybinds.lua, loaded last by
config/terminal/desktop-profile.lua. The choices live in ~/.config/anserin/hyprland/keybind-choices.json.
A key already used by anything (the user's binds, Anserin's, Infinite desktop) is refused: exit 3, and stderr names it.
"""
import json
import os
from pathlib import Path
import shlex
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ANSERIN_ROOT = HERE.parent.parent
HOME = Path.home()
DEFAULT_CONFIG = Path(os.environ.get('XDG_CONFIG_HOME') or HOME / '.config') / 'hypr' / 'hyprland.lua'
ANSERIN_CONFIG = HOME / '.config' / 'anserin'
CHOICES = ANSERIN_CONFIG / 'hyprland' / 'keybind-choices.json'
OVERRIDES = ANSERIN_CONFIG / 'hyprland' / 'user-keybinds.lua'
STATE = Path(os.environ.get('QS_STATE_DIR') or HOME / '.local' / 'state' / 'anserin')

MODS = {'SHIFT': 1, 'CAPS': 2, 'CTRL': 4, 'CONTROL': 4, 'ALT': 8, 'MOD2': 16, 'MOD3': 32, 'SUPER': 64, 'WIN': 64,
        'LOGO': 64, 'MOD4': 64, 'META': 64, 'MOD5': 128}
MOD_ORDER = [(64, 'SUPER'), (4, 'CTRL'), (8, 'ALT'), (1, 'SHIFT')]
MODIFIER_KEYS = {'super_l', 'super_r', 'control_l', 'control_r', 'alt_l', 'alt_r', 'shift_l', 'shift_r', 'meta_l',
                 'meta_r', 'iso_level3_shift'}
ANSERIN_LABELS = {
    'clipboard': 'Clipboard',
    'control': 'Control Center',
    'lock': 'Lock screen',
    'screenshot': 'Screenshot',
    'wallpaper': 'Wallpaper',
    'left-panel': 'Left panel',
    'right-panel': 'Right panel',
    'ai-panel': 'AI panel',
}
ANSERIN_HAS_DEFAULT = {'clipboard', 'control', 'lock', 'screenshot'}
ANSERIN_IDS = set(ANSERIN_LABELS)


def is_none(value):
    return isinstance(value, str) and value.strip().lower() == 'none'
GROUPS = ['apps', 'windows', 'workspaces', 'media', 'other']

MEDIA_LABELS = {
    'xf86audioraisevolume': 'Volume up', 'xf86audiolowervolume': 'Volume down', 'xf86audiomute': 'Mute',
    'xf86audiomicmute': 'Mute microphone', 'xf86monbrightnessup': 'Brightness up',
    'xf86monbrightnessdown': 'Brightness down', 'xf86audionext': 'Next track', 'xf86audioprev': 'Previous track',
    'xf86audioplay': 'Play', 'xf86audiopause': 'Pause', 'xf86audiostop': 'Stop',
}
SKIP_WORDS = {'command', '-v', 'exec', 'env', 'sh', 'bash', '-c', 'uwsm', 'app', '--', 'setsid', 'nohup'}


class Refused(Exception):
    """A change that cannot be made (exit 3 = the key is taken, 4 = anything else)."""

    def __init__(self, message, code=4):
        super().__init__(message)
        self.code = code


# ---------------------------------------------------------------- keys
def parse(keys):
    """'SUPER + shift + q' -> (65, 'q'); raises ValueError for an unknown modifier or no key."""
    parts = [p.strip() for p in str(keys).split('+') if p.strip()]
    if not parts:
        raise ValueError('no key')
    mask = 0
    for part in parts[:-1]:
        if part.upper() not in MODS:
            raise ValueError('unknown modifier ' + part)
        mask |= MODS[part.upper()]
    return mask, parts[-1].lower()


def pretty(keys):
    """'super+shift+q' -> 'SUPER + SHIFT + Q' (modifiers in one order, letters upper case)."""
    mask, key = parse(keys)
    last = str(keys).split('+')[-1].strip()
    if len(last) == 1:
        last = last.upper()
    return ' + '.join([name for bit, name in MOD_ORDER if mask & bit] + [last])


def ident(keys):
    try:
        mask, key = parse(keys)
        return '%d:%s' % (mask, key)
    except ValueError:
        return str(keys)


def live_binds():
    try:
        out = subprocess.run(['hyprctl', 'binds', '-j'], capture_output=True, text=True, timeout=10, check=True).stdout
        return json.loads(out)
    except (OSError, subprocess.SubprocessError, ValueError):
        return None


def live_ident(bind):
    key = str(bind.get('key') or '')
    if not key and bind.get('keycode'):
        key = 'code:%d' % int(bind['keycode'])
    return '%d:%s' % (int(bind.get('modmask', 0)), key.lower())


def is_anserin(bind):
    return str(bind.get('description') or '').startswith('Anserin')


# ---------------------------------------------------------------- reading the user's config
def hypr_config():
    """The config this Hyprland was started with (--config / -c), else the usual place."""
    try:
        sig = os.environ.get('HYPRLAND_INSTANCE_SIGNATURE', '')
        out = subprocess.run(['hyprctl', 'instances', '-j'], capture_output=True, text=True, timeout=5, check=True).stdout
        pid = next((int(i['pid']) for i in json.loads(out) if i.get('instance') == sig), 0)
        args = Path('/proc/%d/cmdline' % pid).read_bytes().decode().split('\0') if pid else []
        for i, a in enumerate(args[:-1]):
            if a in ('--config', '-c'):
                return Path(args[i + 1]).expanduser()
    except (OSError, ValueError, KeyError, subprocess.SubprocessError):
        pass
    return DEFAULT_CONFIG


def read_config():
    config = hypr_config()
    if config.suffix != '.lua' or not config.exists():
        return None, 'Only a Hyprland Lua config (hyprland.lua) can be read.'
    try:
        out = subprocess.run(['lua', str(HERE / 'hypr-binds-read.lua'), str(config), str(ANSERIN_ROOT),
                              str(ANSERIN_CONFIG)], capture_output=True, text=True, timeout=15)
    except FileNotFoundError:
        return None, 'The lua command is missing (it comes with the lua package).'
    except subprocess.SubprocessError as error:
        return None, str(error)
    if out.returncode:
        return None, (out.stderr or 'Could not read hyprland.lua').strip().splitlines()[-1]
    data = json.loads(out.stdout)
    note = '; '.join(data.get('notes') or [])
    return data.get('binds') or [], note


def program_of(command):
    try:
        words = shlex.split(command)
    except ValueError:
        words = command.split()
    for word in words:
        if word in SKIP_WORDS or word.startswith('-') or '=' in word.split('/')[0]:
            continue
        return word.rsplit('/', 1)[-1]
    return command


def describe(rec):
    """(group, icon, label, detail) for one of the user's binds."""
    action, keys = rec.get('action') or '', rec.get('keys') or ''
    key = keys.split('+')[-1].strip().lower()
    desc = rec.get('description') or ''
    if key in MEDIA_LABELS or key.startswith('xf86'):
        return 'media', '󰝚', desc or MEDIA_LABELS.get(key, keys.split('+')[-1].strip()), action
    if action.startswith(('hl.dsp.exec_cmd(', 'hl.dsp.exec_raw(')):
        try:
            command = json.loads(action[action.index('(') + 1:action.rindex(')')].split(', {')[0])
        except ValueError:
            command = action
        name = program_of(command)
        if 'hyprshutdown' in command or "hl.dsp.exit()" in command:
            label = 'Log out'
        elif name in ('anserin', 'serpantinum'):
            rest = [w for w in command.split()[1:] if not w.startswith('-')]
            label = 'Anserin ' + ' '.join(rest[:2]) if rest else 'Anserin'
            if '--edit' in command:
                label += ' (edit)'
        else:
            label = 'Open ' + name
        return 'apps', '󰀻', desc or label, command
    if 'workspace = ' in action or '.workspace.' in action:
        target = action.split('workspace = ', 1)[-1].rstrip(')}').strip('"') if 'workspace = ' in action else ''
        if '.toggle_special(' in action:
            special = action.split('(', 1)[1].rstrip(')').strip('"') or 'special'
            return 'workspaces', '󰕰', desc or 'Show ' + special + ' workspace', action
        if target.startswith('special:'):
            return 'workspaces', '󰕰', desc or 'Send window to ' + target[8:] + ' workspace', action
        if target in ('e+1', 'e-1', 'r+1', 'r-1', 'm+1', 'm-1'):
            word = 'Next' if target.endswith('+1') else 'Previous'
            return 'workspaces', '󰕰', desc or word + ' workspace', action
        if action.startswith('hl.dsp.window.move('):
            return 'workspaces', '󰕰', desc or 'Send window to workspace ' + target, action
        return 'workspaces', '󰕰', desc or 'Workspace ' + target, action
    windows = {
        'hl.dsp.window.close(': 'Close window', 'hl.dsp.window.kill(': 'Kill window',
        'hl.dsp.window.float(': 'Float window', 'hl.dsp.window.pseudo(': 'Pseudo tile',
        'hl.dsp.window.fullscreen(': 'Fullscreen', 'hl.dsp.window.drag(': 'Move window (drag)',
        'hl.dsp.window.resize(': 'Resize window (drag)', 'hl.dsp.window.pin(': 'Pin window',
        'hl.dsp.layout("togglesplit")': 'Toggle split', 'hl.dsp.focus({direction': 'Focus ',
    }
    for prefix, label in windows.items():
        if action.startswith(prefix):
            if label == 'Focus ':
                label += action.split('"')[1] if '"' in action else ''
            return 'windows', '󰖯', desc or label, action
    if action.startswith(('hl.dsp.window.', 'hl.dsp.layout(', 'hl.dsp.group.', 'hl.dsp.focus(')):
        name = action[len('hl.dsp.'):].split('(')[0].replace('window.', '').replace('_', ' ')
        return 'windows', '󰖯', desc or name.capitalize(), action
    if not action:
        return 'other', '󰘳', desc or 'Script', 'A Lua function (cannot be moved)'
    return 'other', '󰘳', desc or action[len('hl.dsp.'):].split('(')[0].replace('_', ' ').capitalize(), action


# ---------------------------------------------------------------- choices and the override file
def load_choices():
    try:
        data = json.loads(CHOICES.read_text())
    except (OSError, ValueError):
        data = {}
    return {'user': dict(data.get('user') or {}), 'anserin': dict(data.get('anserin') or {})}


def write_atomic(path, text):
    if path.exists() and path.read_text() == text:
        return False
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + '.tmp')
    tmp.write_text(text)
    tmp.replace(path)
    return True


def save_choices(choices):
    write_atomic(CHOICES, json.dumps(choices, indent=1, sort_keys=True) + '\n')


def lua_string(text):
    return json.dumps(text, ensure_ascii=False)


def overrides_text(choices, records):
    lines = ['-- Written by Anserin (Control -> Keybind, src/scripts/user-keybinds.py): your binds moved to other keys.',
             '-- Your own hyprland.lua is unchanged; changes here are replaced.']
    by_id = {}
    for rec in records:
        by_id.setdefault(ident(rec['keys']), []).append(rec)
    for old, new in sorted(choices['user'].items()):
        recs = [r for r in by_id.get(old, []) if movable(r)[0]]
        if not recs:
            continue
        lines.append('hl.unbind(%s)' % lua_string(recs[0]['keys']))
        if is_none(new):
            continue
        for rec in recs:
            opts = rec.get('opts') or ''
            lines.append('hl.bind(%s, %s%s)' % (lua_string(new), rec['action'], ', ' + opts if opts else ''))
    return '\n'.join(lines) + '\n'


def movable(rec):
    if not rec.get('action'):
        return False, 'It runs a Lua function, so it cannot be moved.'
    if rec.get('submap'):
        return False, 'It belongs to the submap ' + rec['submap'] + '.'
    if rec.get('late'):
        return False, 'It is made after Anserin loads, so it cannot be moved.'
    key = rec['keys'].split('+')[-1].strip().lower()
    if key.startswith('mouse'):
        return False, 'Mouse binds cannot be moved here.'
    if not rec.get('enabled', True):
        return False, 'It is turned off in your config.'
    return True, ''


# ---------------------------------------------------------------- the page's list
def anserin_items(choices):
    try:
        state = json.loads((STATE / 'keybinds.json').read_text())
    except (OSError, ValueError):
        state = []
    items = []
    seen = set()
    for item in state:
        aid = item.get('id')
        if aid not in ANSERIN_IDS:
            continue
        seen.add(aid)
        items.append({'id': aid, 'label': item.get('label', aid), 'icon': item.get('icon', '󰌌'),
                      'keys': item.get('keys', ''), 'wanted': item.get('wanted', ''),
                      'changed': aid in choices['anserin']})
    for aid, label in ANSERIN_LABELS.items():
        if aid in seen:
            continue
        picked = choices['anserin'].get(aid, '')
        shown = '' if is_none(picked) else picked
        items.append({'id': aid, 'label': label, 'icon': '󰚩' if aid == 'ai-panel' else '󰌌',
                      'keys': shown, 'wanted': picked, 'changed': aid in choices['anserin']})
    return items


def build_list():
    choices = load_choices()
    records, note = read_config()
    live = live_binds()
    result = {'binds': [], 'anserin': anserin_items(choices), 'note': note or '', 'readable': records is not None}
    if records is None:
        return result
    # a moved bind whose line is gone from the user's config: drop it, so it does not live on in the override file
    known = {ident(r['keys']) for r in records if not r.get('submap')}
    stale = [rid for rid in choices['user'] if rid not in known]
    if stale and not note:
        for rid in stale:
            choices['user'].pop(rid)
        save_choices(choices)
        if write_atomic(OVERRIDES, overrides_text(choices, records)):
            try:
                reload_hyprland()
            except Refused as error:
                result['note'] = str(error)
        live = live_binds()
    live_by_key = {}
    for bind in live or []:
        if not bind.get('submap'):
            live_by_key.setdefault(live_ident(bind), []).append(bind)
    seen = set()
    for rec in records:
        if not rec.get('enabled', True) or rec.get('submap'):
            continue
        rid = ident(rec['keys'])
        if rid in seen:
            continue
        seen.add(rid)
        override = choices['user'].get(rid)
        disabled = is_none(override)
        current = '' if disabled else (override or rec['keys'])
        if live is not None and not disabled:
            here = live_by_key.get(ident(current), [])
            # replaced by Anserin (Infinite desktop, Scrollable Tiling) or not active at all: not shown (Mo)
            if not here or any(is_anserin(b) for b in here):
                continue
        group, icon, label, detail = describe(rec)
        if group == 'media':
            continue  # media keys are not listed (Mo 2026-12-05); they still count as taken keys
        ok, why = movable(rec)
        if disabled:
            shown = ''
        else:
            try:
                shown = pretty(current)
            except ValueError:
                shown = current
        result['binds'].append({'id': rid, 'keys': shown, 'original': rec['keys'], 'label': label, 'detail': detail,
                                'group': group, 'icon': icon, 'changed': rid in choices['user'], 'editable': ok,
                                'why': why, 'order': rec.get('order', 0)})
    result['binds'].sort(key=lambda b: (GROUPS.index(b['group']), b['order']))
    return result


# ---------------------------------------------------------------- changing keys
def owner_of(target, skip_user=None, skip_anserin=None):
    """Who uses `target` (an ident) now: a label, or ''."""
    choices = load_choices()
    records, _ = read_config()
    for rec in records or []:
        rid = ident(rec['keys'])
        if rid == skip_user or not rec.get('enabled', True) or rec.get('submap'):
            continue
        override = choices['user'].get(rid)
        if is_none(override):
            continue
        if ident(override or rec['keys']) == target:
            return describe(rec)[2] + ' (your bind)'
    for bind in live_binds() or []:
        if bind.get('submap') or live_ident(bind) != target:
            continue
        desc = str(bind.get('description') or '')
        if desc.startswith('Anserin key: '):
            if skip_anserin and desc == 'Anserin key: ' + skip_anserin:
                continue
            return 'Anserin ' + desc[len('Anserin key: '):]
        if desc.startswith('Anserin inf desktop'):
            return 'Anserin Infinite desktop'
        if desc.startswith('Anserin Scrollable'):
            return 'Anserin Scrollable Tiling'
        return desc or 'another bind'
    try:
        for item in json.loads((STATE / 'keybinds.json').read_text()):
            if not item.get('keys'):
                continue
            label = item.get('label') or item.get('id', '')
            if skip_anserin and label == skip_anserin:
                continue
            if ident(item['keys']) == target:
                return 'Anserin ' + label
    except (OSError, ValueError):
        pass
    return ''


def check_new_keys(keys):
    try:
        mask, key = parse(keys)
    except ValueError as error:
        raise Refused('These keys cannot be used: %s.' % error)
    if key in MODIFIER_KEYS or key.upper() in MODS:
        raise Refused('Add a key that is not SUPER, CTRL, ALT or SHIFT.')
    if key == 'escape' and mask == 0:
        raise Refused('Esc alone cannot be a shortcut.')
    return pretty(keys)


def reload_hyprland():
    result = subprocess.run(['hyprctl', 'reload', 'config-only'], capture_output=True, text=True, timeout=10)
    if result.returncode:
        raise Refused('Hyprland reload failed: ' + (result.stderr or result.stdout).strip())


def apply_user(choices):
    records, _ = read_config()
    if records is None:
        raise Refused('Your hyprland.lua could not be read.')
    save_choices(choices)
    if write_atomic(OVERRIDES, overrides_text(choices, records)):
        reload_hyprland()


def set_user(rid, keys):
    clearing = is_none(keys) or str(keys).strip() == ''
    if not clearing:
        keys = check_new_keys(keys)
    records, _ = read_config()
    same = [r for r in records or [] if ident(r['keys']) == rid and not r.get('submap') and r.get('enabled', True)]
    if not same:
        raise Refused('That bind is no longer in your config.')
    rec = same[0]
    # everything on these keys moves together; one that cannot be bound again would be lost
    for other in same:
        ok, why = movable(other)
        if not ok:
            raise Refused(why)
    choices = load_choices()
    if clearing:
        if is_none(choices['user'].get(rid)):
            return ''
        choices['user'][rid] = 'none'
        apply_user(choices)
        return ''
    cur = choices['user'].get(rid)
    if not is_none(cur) and ident(keys) == ident(cur or rec['keys']):
        return keys
    taken = owner_of(ident(keys), skip_user=rid)
    if taken:
        raise Refused('%s is already used by %s.' % (keys, taken), 3)
    if ident(keys) == rid:
        choices['user'].pop(rid, None)
    else:
        choices['user'][rid] = keys
    apply_user(choices)
    return keys


def clear_user(rid):
    return set_user(rid, 'none')


def reset_user(rid):
    choices = load_choices()
    if rid not in choices['user']:
        return ''
    records, _ = read_config()
    rec = next((r for r in records or [] if ident(r['keys']) == rid), None)
    original = rec['keys'] if rec else rid
    taken = owner_of(rid, skip_user=rid) if rec else ''
    if taken:
        raise Refused('%s is now used by %s.' % (pretty(original), taken), 3)
    choices['user'].pop(rid)
    apply_user(choices)
    return pretty(original) if rec else ''


def anserin_label(aid):
    return ANSERIN_LABELS[aid]


def run_anserin_keys():
    result = subprocess.run([sys.executable, str(HERE / 'hypr-keybinds.py')], capture_output=True, text=True, timeout=30)
    if result.returncode:
        raise Refused((result.stderr or 'Could not save Anserin keys').strip().splitlines()[-1])


def set_anserin(aid, keys):
    if aid not in ANSERIN_IDS:
        raise Refused('Unknown Anserin shortcut.')
    if is_none(keys) or str(keys).strip() == '':
        choices = load_choices()
        if aid in ANSERIN_HAS_DEFAULT:
            choices['anserin'][aid] = 'none'
        else:
            choices['anserin'].pop(aid, None)
        save_choices(choices)
        run_anserin_keys()
        return ''
    keys = check_new_keys(keys)
    taken = owner_of(ident(keys), skip_anserin=anserin_label(aid))
    if taken:
        raise Refused('%s is already used by %s.' % (keys, taken), 3)
    choices = load_choices()
    choices['anserin'][aid] = keys
    save_choices(choices)
    run_anserin_keys()
    return keys


def clear_anserin(aid):
    return set_anserin(aid, 'none')


def reset_anserin(aid):
    choices = load_choices()
    if choices['anserin'].pop(aid, None) is None:
        return ''
    save_choices(choices)
    run_anserin_keys()
    try:
        state = json.loads((STATE / 'keybinds.json').read_text())
        for item in state:
            if item.get('id') == aid:
                return item.get('keys', '')
    except (OSError, ValueError):
        pass
    return ''


def main(argv):
    if len(argv) < 2:
        print(__doc__, file=sys.stderr)
        return 2
    command, rest = argv[1], argv[2:]
    if command == 'list':
        print(json.dumps(build_list(), ensure_ascii=False))
        return 0
    actions = {'set-user': (set_user, 2), 'clear-user': (clear_user, 1), 'reset-user': (reset_user, 1),
               'set-anserin': (set_anserin, 2), 'clear-anserin': (clear_anserin, 1),
               'reset-anserin': (reset_anserin, 1)}
    if command not in actions or len(rest) != actions[command][1]:
        print(__doc__, file=sys.stderr)
        return 2
    try:
        print(actions[command][0](*rest))
    except Refused as error:
        print(str(error), file=sys.stderr)
        return error.code
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main(sys.argv))
    except (OSError, subprocess.SubprocessError, ValueError, KeyError) as error:
        print('Keybind: %s' % error, file=sys.stderr)
        sys.exit(1)
