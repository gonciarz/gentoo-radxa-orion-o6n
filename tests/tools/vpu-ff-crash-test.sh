#!/bin/bash
# Copyright 2026 The gentoo-radxa-orion-o6n authors
# SPDX-License-Identifier: GPL-2.0-only
# vpu-ff-crash-test: five videos at once in Firefox, again and again, in an invisible desktop (headless
# mutter), to catch the crash of the decoding process (RDD) and its backtrace.
#   RUNS=10 MODE=page SANDBOX=0 bash tests/tools/vpu-ff-crash-test.sh
# MODE=tabs   five tabs, as a user would open them     MODE=page  five videos playing on one page
# SANDBOX=0   the RDD sandbox is off, so the kernel can write a core dump; only for local files
# Everything is in /tmp/o6n-fftest; the desktop session and the user's Firefox profile are not touched.
set -u
export W=/tmp/o6n-fftest V="${VPU_CLIPS:-$HOME/vpu-test}"
export RUNS=${RUNS:-8} MODE=${MODE:-page} SANDBOX=${SANDBOX:-1} SECS=${SECS:-14} LOGGING=${LOGGING:-1}
export FILES="${FILES:-test-h264.mp4 test-hevc.mp4 all/vp8.webm all/vp9.webm test-av1.webm}"
export C=$W/crash-$MODE-$SANDBOX
mkdir -p $W/{run,home}; chmod 700 $W/run; rm -rf $C; mkdir -p $C

{ echo '<!doctype html><title>five</title><body style="margin:0;background:#000">'
  for f in $FILES; do echo "<video muted autoplay loop width=800 src=\"file://$V/$f\"></video>"; done; } > $W/five.html

cat > $W/session-crash.sh <<'EOS'
#!/bin/bash
mutter --headless --wayland --no-x11 --wayland-display=o6n-test --virtual-monitor 2560x1440@60 > $C/mutter.log 2>&1 &
M=$!
trap 'kill $M 2>/dev/null' EXIT
for i in $(seq 50); do [ -S $XDG_RUNTIME_DIR/o6n-test ] && break; sleep 0.2; done
[ -S $XDG_RUNTIME_DIR/o6n-test ] || { echo "mutter did not start"; tail -5 $C/mutter.log; exit 1; }
export WAYLAND_DISPLAY=o6n-test MOZ_ENABLE_WAYLAND=1
ulimit -c unlimited
[ $SANDBOX = 0 ] && export MOZ_DISABLE_RDD_SANDBOX=1
for r in $(seq $RUNS); do
  P=$W/home/prof-crash; rm -rf $P; mkdir -p $P $C/$r; cd $C/$r
  cat > $P/user.js <<'EOP'
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("browser.aboutwelcome.enabled", false);
user_pref("datareporting.policy.dataSubmissionEnabled", false);
user_pref("toolkit.telemetry.enabled", false);
user_pref("app.normandy.enabled", false);
user_pref("app.update.enabled", false);
user_pref("network.captive-portal-service.enabled", false);
user_pref("network.connectivity-service.enabled", false);
user_pref("media.autoplay.default", 0);
EOP
  if [ $MODE = tabs ]; then U=(); for f in $FILES; do U+=("file://$V/$f"); done; else U=("file://$W/five.html"); fi
  [ $LOGGING = 1 ] && export MOZ_LOG="FFmpegVideo:5,PlatformDecoderModule:5" MOZ_LOG_FILE=$C/$r/ff
  timeout -k 5 $SECS firefox -no-remote -profile $P "${U[@]}" > $C/$r/err 2>&1
done
rm -rf $W/home/prof-crash
EOS
chmod +x $W/session-crash.sh
env -u WAYLAND_DISPLAY -u DISPLAY -u DBUS_SESSION_BUS_ADDRESS HOME=$W/home XDG_RUNTIME_DIR=$W/run \
  XDG_CONFIG_HOME=$W/home/.config XDG_CACHE_HOME=$W/home/.cache XDG_DATA_HOME=$W/home/.local/share \
  GSETTINGS_BACKEND=memory dbus-run-session -- $W/session-crash.sh > $C/session.log 2>&1
grep "did not start" -A5 $C/session.log

echo "mode $MODE, sandbox $SANDBOX, $RUNS runs of $SECS s; files: $FILES"
n=0
for r in $(seq $RUNS); do
  a=$(grep -c AbnormalShutdown $C/$r/err); [ $a -gt 0 ] && n=$((n+1))
  core=$(find $C/$r -name 'core*' -size +0 | head -1)
  echo "run $r: crash $a, V4L2 decoders $(cat $C/$r/ff*.moz_log 2>/dev/null | grep -aoE 'V4L2 codec [a-z0-9_]+' | sort -u | wc -l), V4L2 frames $(cat $C/$r/ff*.moz_log 2>/dev/null | grep -ac 'V4L2 Got one'), software starts $(cat $C/$r/ff*.moz_log 2>/dev/null | grep -ac 'IsHardwareAccelerated=false')${core:+, core $(du -h $core | cut -f1)}"
done
echo "crashed: $n of $RUNS"
grep -hviE "^$|shader|GL_EXT|void main|GetShader|\(asas\)|dconf|glib|gtk" $C/*/err | sed -E 's/[0-9]+/N/g' | sort | uniq -c | sort -rn | head -8 | cut -c1-220
core=$(find $C -name 'core*' -size +0 | head -1)
if [ -n "$core" ]; then
  echo "=== backtrace of $core"
  gdb -batch -nx -ex "set pagination off" -ex "set debuginfod enabled off" -ex "info threads" -ex bt -ex "info registers pc lr sp x0 x1 x2" -ex "x/6i \$pc-12" -ex "thread apply all bt 14" /usr/lib64/firefox/firefox $core 2>&1 | grep -vE "^\[New LWP|warning: Can't open|^$|Reading symbols" | cut -c1-190 | head -170
fi
