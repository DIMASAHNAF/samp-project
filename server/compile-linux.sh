#!/usr/bin/env bash
set -euo pipefail

BASE="/home/samp/server"
INC_ROOT="/tmp/samp_inc"
OUT_AMX="/tmp/rrp_new.amx"
TARGET_AMX="$BASE/gamemodes/rrp.amx"

cleanup() {
    rm -rf "$INC_ROOT" "$OUT_AMX"
}
trap cleanup EXIT

rm -rf "$INC_ROOT" "$OUT_AMX"
mkdir -p "$INC_ROOT"

python3 - << 'PY'
import os, shutil

base = '/home/samp/server'
inc_root = '/tmp/samp_inc'
layers = [
    f'{base}/pawno/include',
    f'{base}/include',
    f'{base}/includes',
]
deps = f'{base}/dependencies'
for d in sorted(os.listdir(deps)):
    p = os.path.join(deps, d)
    if os.path.isdir(p) and not d.startswith('.'):
        layers.append(p)
        sub = os.path.join(p, 'include')
        if os.path.isdir(sub):
            layers.append(sub)
        src = os.path.join(p, 'src/v1.9.59')
        if os.path.isdir(src):
            layers.append(src)

for layer in layers:
    for entry in os.listdir(layer):
        s = os.path.join(layer, entry)
        t = os.path.join(inc_root, entry)
        if os.path.isdir(s):
            shutil.copytree(s, t, dirs_exist_ok=True)
        else:
            shutil.copy2(s, t)
PY

echo "[compile-linux] Compiling $BASE/gamemodes/rrp.pwn..."
cd "$BASE/gamemodes"
export LD_LIBRARY_PATH="/opt/pawnc10/pawnc-3.10.10-linux/lib:${LD_LIBRARY_PATH:-}"
pawncc rrp.pwn "-o$OUT_AMX" "-i$INC_ROOT" "-;+" "-(+" -d3 -w203

if [[ ! -s "$OUT_AMX" ]]; then
    echo "[compile-linux] ERROR: Output AMX missing or empty!"
    exit 1
fi

cp "$OUT_AMX" "$TARGET_AMX"
chown samp:samp "$TARGET_AMX"
chmod 644 "$TARGET_AMX"
echo "[compile-linux] SUCCESS: Updated $TARGET_AMX ($(stat -c%s "$TARGET_AMX") bytes)"
