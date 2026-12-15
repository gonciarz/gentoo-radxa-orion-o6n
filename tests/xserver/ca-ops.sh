#!/bin/sh
# Component-alpha composites (8 ops x solid/pixmap source x depth 32/24) on an Xwayland binary,
# compared with the same binary's CPU path (-glamor off). Runs as a rootful window on :19.
#   testing/xwayland-glamor/ca-ops.sh [/path/to/Xwayland]      (default /usr/bin/Xwayland)
# Expected with the two-pass fix: 0 cases off by more than 2. Stock 24.1.15 on libmali: 28 of 32.
set -u
here=$(cd "$(dirname "$0")" && pwd); bin=${1:-/usr/bin/Xwayland}; out=${TMPDIR:-/tmp}/caops
cc -O1 -o "$out" "$here/caops.c" $(pkg-config --cflags --libs x11 xrender) || exit 1
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)} WAYLAND_DISPLAY=${WAYLAND_DISPLAY:-wayland-0}
one() { "$bin" :19 "$@" -geometry 200x120 -noreset > "$out.log" 2>&1 & xp=$!; sleep 3
        DISPLAY=:19 timeout 20 "$out"; kill $xp 2>/dev/null; wait $xp 2>/dev/null; }
one -glamor off > "$out.ref"; one > "$out.gl"
python3 -I - "$out.ref" "$out.gl" <<'PY'
import sys
ref, gl = ([l.split() for l in open(f)] for f in sys.argv[1:])
px = lambda h: [int(h[i:i+2], 16) for i in range(0, 8, 2)]
bad = 0
for r, g in zip(ref, gl):
    d = max(abs(a - b) for a, b in zip(px(r[3]), px(g[3]))); bad += d > 2
    print(f"{' '.join(r[:3]):28} cpu {r[3]}  glamor {g[3]}  diff {d}")
print(f"cases off by more than 2: {bad}/{len(ref)}")
PY
