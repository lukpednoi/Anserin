#!/usr/bin/env bash
# Wait for one keyboard layout switch event and exit cleanly.
# Replaces itself with a single python3 process (direct Unix socket on Hyprland;
# PR_SET_PDEATHSIG for swaymsg/niri children) so SIGKILL on QProcess teardown never orphans children.

COMPOSITOR="${1:-hyprland}"

if ! command -v python3 >/dev/null 2>&1; then
    exec sleep 10
fi

exec python3 -I -u - "$COMPOSITOR" <<'PY'
import ctypes
import json
import os
import signal
import socket
import subprocess
import sys
import time

PR_SET_PDEATHSIG = 1
child_proc = None


def _stop_child():
    global child_proc
    if child_proc is not None and child_proc.poll() is None:
        try:
            child_proc.terminate()
            child_proc.wait(timeout=0.5)
        except Exception:
            try:
                child_proc.kill()
            except Exception:
                pass
    child_proc = None


def _cleanup(*_args):
    _stop_child()
    sys.exit(0)


for _sig in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
    signal.signal(_sig, _cleanup)


def wait_hyprland():
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
    if not sig:
        time.sleep(10)
        return
    xdg = os.environ.get("XDG_RUNTIME_DIR", "")
    candidates = []
    if xdg:
        candidates.append(os.path.join(xdg, "hypr", sig, ".socket2.sock"))
    candidates.append(os.path.join("/tmp/hypr", sig, ".socket2.sock"))
    sock_path = next((p for p in candidates if os.path.exists(p)), "")
    if not sock_path:
        time.sleep(10)
        return
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.connect(sock_path)
            buf = b""
            while True:
                chunk = s.recv(4096)
                if not chunk:
                    time.sleep(1)
                    return
                buf += chunk
                while b"\n" in buf:
                    line, buf = buf.split(b"\n", 1)
                    if line.startswith(b"activelayout>>"):
                        time.sleep(0.05)
                        return
    except OSError:
        time.sleep(1)


def wait_subprocess(cmd, matcher):
    global child_proc
    parent_pid = os.getpid()

    def _set_pdeathsig():
        try:
            ctypes.CDLL(None).prctl(PR_SET_PDEATHSIG, signal.SIGTERM, 0, 0, 0)
        except Exception:
            pass
        if os.getppid() != parent_pid:
            os._exit(0)

    try:
        child_proc = subprocess.Popen(
            cmd,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            bufsize=1,
            preexec_fn=_set_pdeathsig,
        )
    except OSError:
        time.sleep(10)
        return
    try:
        if child_proc.stdout is None:
            time.sleep(1)
            return
        matched = False
        for line in child_proc.stdout:
            if matcher(line):
                matched = True
                time.sleep(0.05)
                return
        if not matched:
            time.sleep(1)
    finally:
        _stop_child()


def match_niri(line):
    if "KeyboardLayoutSwitched" not in line:
        return False
    try:
        obj = json.loads(line)
        return isinstance(obj, dict) and "KeyboardLayoutSwitched" in obj
    except Exception:
        return False


def match_sway(line):
    if "xkb_layout" not in line and "xkb_keymap" not in line:
        return False
    try:
        obj = json.loads(line)
        return isinstance(obj, dict) and obj.get("change") in ("xkb_layout", "xkb_keymap")
    except Exception:
        return False


comp = sys.argv[1] if len(sys.argv) > 1 else "hyprland"
if comp == "niri":
    wait_subprocess(["niri", "msg", "-j", "event-stream"], match_niri)
elif comp == "sway":
    wait_subprocess(["swaymsg", "-t", "subscribe", "-m", '["input"]'], match_sway)
else:
    wait_hyprland()
PY
