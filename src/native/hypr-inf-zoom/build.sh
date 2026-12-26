#!/usr/bin/env bash
# Build Anserin's native Hyprland infinite-zoom plugin ONLY when Hyprland version + ABI match compat.json.
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
COMPAT="$DIR/compat.json"
OUT_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/anserin/plugins"
META_FILE="$OUT_DIR/anserin_inf_zoom.meta.json"

# Verify Hyprland version + ABI against compat.json before compiling anything
CHECK_OUT="$(python3 - "$COMPAT" <<'PY'
import json, shutil, subprocess, sys

compat = json.load(open(sys.argv[1]))
supported = {(e["version"], e["abiHash"]) for e in compat.get("supportedVersions", [])}

def probe(cmd):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=5)
        if r.returncode == 0 and r.stdout.strip():
            return json.loads(r.stdout)
    except Exception:
        pass
    return None

info = probe(["hyprctl", "version", "-j"]) if shutil.which("hyprctl") else None
disk = probe(["Hyprland", "--version-json"]) if shutil.which("Hyprland") else None
# Prefer verifying both when present so an on-disk upgrade blocks building an incompatible plugin
if disk and (disk.get("version"), disk.get("abiHash")) not in supported:
    print(f"UNSUPPORTED\t{disk.get('version', '')}\t{disk.get('abiHash', '')}")
    sys.exit(2)
target = info or disk
if not target:
    print("UNKNOWN\t\t")
    sys.exit(2)
ver, abi = target.get("version", ""), target.get("abiHash", "")
if (ver, abi) not in supported:
    print(f"UNSUPPORTED\t{ver}\t{abi}")
    sys.exit(2)
print(f"OK\t{ver}\t{abi}")
PY
)" || {
    echo "anserin-inf-zoom: Hyprland version/ABI is not in compat.json; skipping build ($CHECK_OUT)." >&2
    exit 2
}

IFS=$'\t' read -r _ VER ABI <<< "$CHECK_OUT"

PKG_VER="$(pkg-config --modversion hyprland 2>/dev/null || true)"
if [ -z "$PKG_VER" ]; then
    echo "anserin-inf-zoom: hyprland headers (pkg-config hyprland) not found; skipping build." >&2
    exit 1
fi
if [ "$PKG_VER" != "$VER" ]; then
    echo "anserin-inf-zoom: hyprland header version ($PKG_VER) != Hyprland version ($VER); refusing build." >&2
    exit 2
fi

OUT_SO="$OUT_DIR/anserin_inf_zoom-${VER}.so"
mkdir -p "$OUT_DIR"

META_OK="0"
if [ -f "$META_FILE" ] && [ -f "$OUT_SO" ]; then
    META_OK="$(python3 - "$META_FILE" "$VER" "$ABI" "$OUT_SO" <<'PY'
import json, sys
try:
    m = json.load(open(sys.argv[1]))
    ok = m.get("version") == sys.argv[2] and m.get("abiHash") == sys.argv[3] and m.get("soPath") == sys.argv[4]
    print("1" if ok else "0")
except Exception:
    print("0")
PY
)"
fi

if [ "$META_OK" = "1" ] && [ -f "$OUT_SO" ] && [ "$OUT_SO" -nt "$DIR/main.cpp" ] && [ "$OUT_SO" -nt "$DIR/CameraMath.hpp" ] && [ "$OUT_SO" -nt "$COMPAT" ] && [ "${1:-}" != "--force" ]; then
    echo "$OUT_SO"
    exit 0
fi

TMP_SO="$OUT_SO.tmp.$$"
TMP_META="$META_FILE.tmp.$$"
trap 'rm -f "$TMP_SO" "$TMP_META"' EXIT
# shellcheck disable=SC2046
${CXX:-g++} -std=gnu++23 -O2 -Wall -Wextra -Wno-unused-parameter -fPIC -shared \
    $(pkg-config --cflags hyprland) \
    "$DIR/main.cpp" -o "$TMP_SO"
mv -f "$TMP_SO" "$OUT_SO"

python3 - "$TMP_META" "$VER" "$ABI" "$OUT_SO" <<'PY'
import json, sys, time
with open(sys.argv[1], "w") as f:
    json.dump({
        "version": sys.argv[2],
        "abiHash": sys.argv[3],
        "soPath": sys.argv[4],
        "builtAt": int(time.time()),
    }, f, indent=2)
    f.write("\n")
PY
mv -f "$TMP_META" "$META_FILE"
trap - EXIT
echo "$OUT_SO"
