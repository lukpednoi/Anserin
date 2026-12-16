#!/usr/bin/env python3
"""Start or stop Anserin in the existing Hyprland session."""
import os
from pathlib import Path
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parent.parent
SESSION_KEYS = {
    'XDG_RUNTIME_DIR', 'WAYLAND_DISPLAY', 'HYPRLAND_INSTANCE_SIGNATURE',
    'XDG_SESSION_ID', 'XDG_SESSION_TYPE', 'XDG_CURRENT_DESKTOP',
    'DBUS_SESSION_BUS_ADDRESS', 'DISPLAY', 'XAUTHORITY',
}


def anserin_running(runtime):
    return subprocess.run([
        'bash', '-c',
        'source "$1"; QS_RUN_DIR="$2"; QS_CACHE_DIR="$3"; mo_pid_valid "$QS_RUN_DIR/anserind.pid"',
        'bash', str(ROOT / 'src/scripts/owned-process.sh'), str(runtime / 'anserin'),
        str(Path.home() / '.cache/anserin'),
    ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0


def child_environment(session):
    environment = {key: value for key, value in os.environ.items()
                   if not key.startswith(('QS_', 'ANSERIN'))}
    environment.update(session)
    environment['XDG_CACHE_HOME'] = str(Path.home() / '.cache/anserin')
    return environment


def launch(daemon, session, run):
    environment = child_environment(session)
    log_path = run / 'fork.log'
    with log_path.open('a') as log:
        offset = log.tell()
        process = subprocess.Popen([str(daemon), 'start'], env=environment,
                                   cwd=ROOT, stdin=subprocess.DEVNULL, stdout=log,
                                   stderr=subprocess.STDOUT, start_new_session=True)
    wait_for_log(process, log_path, offset, 'Configuration Loaded')


def wait_for_log(process, path, offset, marker):
    for _ in range(80):
        if process.poll() is not None:
            raise RuntimeError(f'{path.stem} exited; see {path}')
        with path.open(errors='replace') as log:
            log.seek(offset)
            ready = marker in log.read()
        if ready:
            return
        time.sleep(0.25)
    raise RuntimeError(f'{path.stem} did not become ready within 20 seconds; see {path}')


def transition_environment(session):
    environment = child_environment(session)
    runtime = Path(session['XDG_RUNTIME_DIR'])
    display = Path(session['WAYLAND_DISPLAY'])
    environment['WAYLAND_DISPLAY'] = str(display if display.is_absolute() else runtime / display)
    environment['XDG_RUNTIME_DIR'] = str(runtime / 'anserin')
    return environment


def transition_ipc(session, method):
    return subprocess.run([
        'quickshell', '-p', str(ROOT / 'src/quickshell/core/StartupTransition.qml'),
        'ipc', 'call', 'startup-transition', method,
    ], env=transition_environment(session), capture_output=True, text=True, check=True, timeout=3)


def stop_transition(process, session, run):
    if process.poll() is not None:
        return
    try:
        transition_ipc(session, 'finish')
        process.wait(timeout=2)
    except (subprocess.SubprocessError, OSError):
        subprocess.run([
            'bash', '-c',
            'source "$1"; QS_RUN_DIR="$2"; QS_CACHE_DIR="$3"; mo_stop_tree "$QS_RUN_DIR/startup-transition.pid"',
            'bash', str(ROOT / 'src/scripts/owned-process.sh'), str(run),
            str(Path.home() / '.cache/anserin'),
        ], check=True, timeout=5)


def start_transition(session, run):
    path = run / 'startup-transition.log'
    with path.open('a') as log:
        offset = log.tell()
        process = subprocess.Popen([
            'quickshell', '-p', str(ROOT / 'src/quickshell/core/StartupTransition.qml'),
        ], env=transition_environment(session), cwd=ROOT, stdin=subprocess.DEVNULL,
            stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
    try:
        subprocess.run([
            'bash', '-c', 'source "$1"; mo_pid_write "$2" "$3"',
            'bash', str(ROOT / 'src/scripts/owned-process.sh'),
            str(run / 'startup-transition.pid'), str(process.pid),
        ], check=True, timeout=3)
        wait_for_log(process, path, offset, 'ANSERIN_STARTUP_BLACK')
    except Exception:
        stop_transition(process, session, run)
        raise
    return process


def startup_lock(session):
    command = ['quickshell', '-p', str(ROOT / 'src/quickshell/Shell.qml'), 'ipc', 'call', 'lock']
    environment = child_environment(session)
    subprocess.run(command + ['startup'], env=environment, check=True, capture_output=True, timeout=3)
    for _ in range(40):
        result = subprocess.run(command + ['startupReady'], env=environment, check=True,
                                capture_output=True, text=True, timeout=3)
        if result.stdout.strip() == 'true':
            return
        time.sleep(0.1)
    # Keep the authentication process alive even if readiness confirmation fails.
    raise RuntimeError('anserin started, but its lock was not confirmed; shell left running')


def stop_anserin(session):
    subprocess.run([str(ROOT / 'bin/anserind'), 'stop'],
                   env=child_environment(session), check=True, timeout=30)


def current_session(runtime):
    session = {key: value for key, value in os.environ.items() if key in SESSION_KEYS}
    display = Path(session.get('WAYLAND_DISPLAY', ''))
    if not display.is_absolute():
        display = runtime / display
    signature = session.get('HYPRLAND_INSTANCE_SIGNATURE', '')
    if not display.is_socket() or not signature or not (runtime / 'hypr' / signature / '.socket.sock').is_socket():
        raise RuntimeError('Run anserin -start from a terminal in the current Hyprland session')
    return session


def start_session(action):
    """Open Anserin behind the black fade and land on its lock screen."""
    runtime = Path(os.environ['XDG_RUNTIME_DIR'])
    if anserin_running(runtime):
        if action == 'login':
            print('login: anserin is already running')
        else:
            print("swap-in: anserin is already running (run 'anserin -end' first to stop the running instance)")
        return
    session = current_session(runtime)
    run = runtime / 'anserin'
    run.mkdir(mode=0o700, parents=True, exist_ok=True)
    transition = start_transition(session, run)
    try:
        try:
            launch(ROOT / 'bin/anserind', session, run)
        except Exception:
            stop_anserin(session)
            raise
        startup_lock(session)
    finally:
        stop_transition(transition, session, run)
    print(f'{action}: anserin configuration loaded; locked')


def main(action):
    os.umask(0o077)
    if action in ('login', 'swap-in'):
        start_session(action)
        return
    if action == 'swap-out':
        session = {key: value for key, value in os.environ.items() if key in SESSION_KEYS}
        stop_anserin(session)
        print('swap-out: anserin stopped; Hyprland session left running')
        return
    raise RuntimeError('Expected swap-in, swap-out or login')


if __name__ == '__main__':
    try:
        main(sys.argv[1])
    except Exception as error:
        print(f'Anserin start/stop failed: {error}', file=sys.stderr)
        sys.exit(1)
