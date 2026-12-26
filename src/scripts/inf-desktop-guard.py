#!/usr/bin/env python3
"""Hyprland version & ABI compatibility guard for Anserin's C++ Infinite Desktop plugin.

Checks BOTH the running Hyprland compositor (`hyprctl version -j`) and the installed
Hyprland binary on disk (`Hyprland --version-json`) against
`src/native/hypr-inf-zoom/compat.json`.

If Hyprland has updated, its ABI hash changed, or the verified plugin binary cannot
be built/loaded, Infinite Desktop enters maintenance mode:
- C++ plugin is never loaded (and unloaded if already running)
- Any active infinite desktop workspace is restored cleanly
- Infinite Desktop keybinds are removed and UI controls lock with maintenance status
"""

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[2]
COMPAT_PATH = ROOT / 'src/native/hypr-inf-zoom/compat.json'
BUILD_SCRIPT = ROOT / 'src/native/hypr-inf-zoom/build.sh'


def state_dir() -> Path:
    base = os.environ.get('XDG_STATE_HOME') or str(Path.home() / '.local/state')
    return Path(base) / 'anserin'


def load_compat() -> dict:
    try:
        return json.loads(COMPAT_PATH.read_text(encoding='utf-8'))
    except Exception:
        return {'pluginName': 'anserin-inf-zoom', 'supportedVersions': []}


def probe_json(cmd: list[str]) -> dict | None:
    if not shutil.which(cmd[0]):
        return None
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=5)
        if r.returncode == 0 and r.stdout.strip():
            return json.loads(r.stdout)
    except Exception:
        pass
    return None


def probe_hyprland() -> tuple[dict | None, dict | None]:
    """Return (running_info, installed_info). Supports env override for tests."""
    override = os.environ.get('ANSERIN_INF_TEST_HYPR_JSON', '').strip()
    if override:
        try:
            data = json.loads(override)
            if isinstance(data, dict) and ('running' in data or 'installed' in data):
                return data.get('running'), data.get('installed')
            if isinstance(data, dict):
                return data, data
        except Exception:
            return None, None
    running = probe_json(['hyprctl', 'version', '-j'])
    installed = probe_json(['Hyprland', '--version-json'])
    return running, installed


def check_meta(meta_path: Path, version: str, abi_hash: str, so_path: Path) -> bool:
    if not so_path.is_file() or not meta_path.is_file():
        return False
    try:
        meta = json.loads(meta_path.read_text(encoding='utf-8'))
    except Exception:
        return False
    return (
        meta.get('version') == version
        and meta.get('abiHash') == abi_hash
        and Path(meta.get('soPath', '')).resolve() == so_path.resolve()
    )


def evaluate(ensure_built: bool = False) -> dict:
    compat = load_compat()
    entries = compat.get('supportedVersions', [])
    supported_versions = sorted({e.get('version', '') for e in entries if e.get('version')})
    supported_pairs = {(e.get('version', ''), e.get('abiHash', '')) for e in entries}
    supported_ver_set = {e.get('version', '') for e in entries}

    running, installed = probe_hyprland()
    run_ver = (running or {}).get('version', '')
    run_abi = (running or {}).get('abiHash', '')
    inst_ver = (installed or {}).get('version', '')
    inst_abi = (installed or {}).get('abiHash', '')

    compatible = False
    reason = 'ok'
    target_ver = ''
    target_abi = ''

    if not running and not installed:
        reason = 'hyprland_unknown'
    else:
        # Check installed binary first: if pacman -Syu upgraded Hyprland on disk,
        # immediately mark maintenance even before a reboot.
        checks = []
        if installed:
            checks.append(('installed', inst_ver, inst_abi))
        if running:
            checks.append(('running', run_ver, run_abi))

        mismatch_reason = None
        for _, ver, abi in checks:
            if ver not in supported_ver_set:
                mismatch_reason = 'hyprland_updated'
                break
            if (ver, abi) not in supported_pairs:
                mismatch_reason = 'abi_mismatch'
                break

        if mismatch_reason:
            reason = mismatch_reason
        elif running and installed and (run_ver != inst_ver or run_abi != inst_abi):
            reason = 'hyprland_updated' if run_ver != inst_ver else 'abi_mismatch'
        else:
            compatible = True
            target_ver = run_ver or inst_ver
            target_abi = run_abi or inst_abi

    plugins_dir = state_dir() / 'plugins'
    so_path = plugins_dir / f'anserin_inf_zoom-{target_ver}.so' if target_ver else Path('')
    meta_path = plugins_dir / 'anserin_inf_zoom.meta.json'
    plugin_ready = False

    if compatible and target_ver:
        plugin_ready = check_meta(meta_path, target_ver, target_abi, so_path)
        if not plugin_ready and ensure_built and not os.environ.get('ANSERIN_INF_TEST_HYPR_JSON'):
            try:
                r = subprocess.run([str(BUILD_SCRIPT)], capture_output=True, text=True, timeout=120)
                if r.returncode == 0:
                    plugin_ready = check_meta(meta_path, target_ver, target_abi, so_path)
            except Exception:
                plugin_ready = False
        if not plugin_ready:
            compatible = False
            reason = 'plugin_missing'

    return {
        'compatible': compatible,
        'maintenance': not compatible,
        'reason': reason,
        'runningVersion': run_ver,
        'runningAbiHash': run_abi,
        'installedVersion': inst_ver,
        'installedAbiHash': inst_abi,
        'supportedVersions': supported_versions,
        'pluginPath': str(so_path) if (compatible and plugin_ready) else '',
        'pluginReady': plugin_ready,
        'checkedAt': int(time.time()),
    }


def write_atomic(path: Path, text: str) -> bool:
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists():
        try:
            if path.read_text(encoding='utf-8') == text:
                return False
        except Exception:
            pass
    tmp = path.with_name(f'.{path.name}.tmp.{os.getpid()}')
    tmp.write_text(text, encoding='utf-8')
    tmp.replace(path)
    return True


def lua_str(value: str) -> str:
    escaped = value.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n')
    return f'"{escaped}"'


def write_state(status: dict) -> bool:
    sdir = state_dir()
    write_atomic(sdir / 'inf-desktop-guard.json', json.dumps(status, indent=2) + '\n')
    lua_body = (
        '-- Generated by src/scripts/inf-desktop-guard.py; do not edit.\n'
        'return {\n'
        f'  compatible = {"true" if status["compatible"] else "false"},\n'
        f'  maintenance = {"true" if status["maintenance"] else "false"},\n'
        f'  reason = {lua_str(status["reason"])},\n'
        f'  running_version = {lua_str(status["runningVersion"])},\n'
        f'  running_abi_hash = {lua_str(status["runningAbiHash"])},\n'
        f'  installed_version = {lua_str(status["installedVersion"])},\n'
        f'  plugin_path = {lua_str(status["pluginPath"])},\n'
        '}\n'
    )
    return write_atomic(sdir / 'inf-desktop-guard.lua', lua_body)


def unload_loaded_plugins() -> list[str]:
    """Unload any loaded anserin_inf_zoom plugin from the running Hyprland instance."""
    unloaded = []
    if not shutil.which('hyprctl'):
        return unloaded
    try:
        listed = subprocess.run(['hyprctl', 'plugin', 'list'], capture_output=True, text=True, timeout=5)
        if listed.returncode != 0 or 'anserin-inf-zoom' not in listed.stdout:
            return unloaded
    except Exception:
        return unloaded

    candidates = set()
    pdir = state_dir() / 'plugins'
    if pdir.is_dir():
        for p in pdir.glob('anserin_inf_zoom*.so'):
            candidates.add(str(p))
    meta_path = pdir / 'anserin_inf_zoom.meta.json'
    if meta_path.is_file():
        try:
            sp = json.loads(meta_path.read_text(encoding='utf-8')).get('soPath', '')
            if sp:
                candidates.add(sp)
        except Exception:
            pass
    for path in sorted(candidates):
        try:
            r = subprocess.run(['hyprctl', 'plugin', 'unload', path], capture_output=True, text=True, timeout=5)
            if r.returncode == 0 and 'err' not in r.stdout.lower():
                unloaded.append(path)
        except Exception:
            pass
    return unloaded


def restore_active_inf_desktop() -> None:
    if not shutil.which('hyprctl'):
        return
    try:
        subprocess.run(
            ['hyprctl', 'eval', 'if _G.MoInfiniteDesktop and MoInfiniteDesktop.restore then MoInfiniteDesktop.restore() end'],
            capture_output=True, text=True, timeout=5,
        )
    except Exception:
        pass


def reload_hyprland_config() -> None:
    """Reload Hyprland config-only so desktop.lua & desktop-profile.lua pick up new guard state."""
    if not shutil.which('hyprctl') or not os.environ.get('HYPRLAND_INSTANCE_SIGNATURE'):
        return
    try:
        subprocess.run(['hyprctl', 'reload', 'config-only'], capture_output=True, text=True, timeout=10)
    except Exception:
        pass


def main() -> int:
    parser = argparse.ArgumentParser(description='Anserin Infinite Desktop Hyprland compatibility guard')
    parser.add_argument('--status', action='store_true', help='Print guard status JSON and write state files')
    parser.add_argument('--ensure-built', action='store_true', help='Build plugin if compatible and missing/stale')
    parser.add_argument('--apply', action='store_true', help='Enforce maintenance state (unload/restore/sync binds)')
    parser.add_argument('--no-write', action='store_true', help='Do not write state files (dry check)')
    args = parser.parse_args()

    status = evaluate(ensure_built=args.ensure_built)
    lua_changed = False
    if not args.no_write:
        lua_changed = write_state(status)

    if args.apply:
        if status['maintenance']:
            restore_active_inf_desktop()
            unloaded = unload_loaded_plugins()
            if lua_changed or unloaded:
                reload_hyprland_config()
        elif lua_changed:
            reload_hyprland_config()

    print(json.dumps(status))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
