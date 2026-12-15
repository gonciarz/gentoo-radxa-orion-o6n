#!/bin/sh
# Test an Xwayland binary's glamor shaders without touching the session: run it as a
# rootful window on display :19 and draw grey text, subpixel text and component-alpha squares.
#   testing/xwayland-glamor/run.sh [/path/to/Xwayland]      (default /usr/bin/Xwayland)
# The window stays black until focused; the test reads pixels from the X server, not the screen.
# Expected with the fix: client exit 0, grey text 0 coloured, rgb text many coloured.
# Known: on libmali the squares stay white with both binaries: no dual blend there, and glamor's
# two-pass component-alpha path draws nothing (a separate bug; -glamor off draws them right).
set -u
here=$(cd "$(dirname "$0")" && pwd); bin=${1:-/usr/bin/Xwayland}; out=${TMPDIR:-/tmp}/glyphtest
cc -O1 -o "$out" "$here/glyphtest.c" $(pkg-config --cflags --libs x11 xrender xft fontconfig) || exit 1
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)} WAYLAND_DISPLAY=${WAYLAND_DISPLAY:-wayland-0}
"$bin" :19 -geometry 640x240 -noreset > "$out.log" 2>&1 & xp=$!
sleep 3
DISPLAY=:19 timeout 20 "$out"; echo "client exit $?"
if kill -0 $xp 2>/dev/null; then echo "Xwayland alive"; kill $xp; else echo "Xwayland DEAD"; fi
wait $xp 2>/dev/null
grep -E "GLSL|Fatal|S0060" "$out.log"
