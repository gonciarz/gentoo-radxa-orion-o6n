#!/bin/bash
# Copyright 2026 The gentoo-radxa-orion-o6n authors
# SPDX-License-Identifier: GPL-2.0-only
# vpu-test-apps: Showtime and Firefox on the VPU without a screen (headless mutter, real GPU).
# Plays every codec, and AV1/VP9 in typical web sizes, and reports which decoder was used.
# Run as a normal user: bash tests/vpu-test-apps.sh
# Session, home, Firefox profiles, clips and logs are all in /tmp/o6n-fftest; the desktop
# session and the user's own Firefox profile are not touched. The Firefox sandbox stays on.
set -u
export W=/tmp/o6n-fftest V="${VPU_CLIPS:-$HOME/vpu-test}/all"
export CODECS="h264.mkv:h264 hevc.mkv:hevc vp9.webm:vp9 vp8.webm:vp8 av1.webm:av1"
export SIZES="256x144 426x240 640x360 480x854 608x1080 854x480 1280x720 1920x1080"
mkdir -p $W/{run,home,clips,logs}; chmod 700 $W/run; rm -f $W/logs/*

# Firefox doesn't play Matroska: H.264/HEVC are copied into MP4
for c in h264 hevc; do [ -s $W/clips/$c.mp4 ] || ffmpeg -nostdin -loglevel error -y -i $V/$c.mkv -an -c copy $([ $c = hevc ] && echo -tag:v hvc1) $W/clips/$c.mp4; done
for s in $SIZES; do
  SRC="testsrc2=s=$s:r=30:d=6"
  [ -s $W/clips/av1-$s.webm ] || ffmpeg -nostdin -loglevel error -y -f lavfi -i $SRC -pix_fmt yuv420p -c:v libsvtav1 -preset 10 -crf 35 $W/clips/av1-$s.webm 2>/dev/null || echo "encoding av1 $s failed"
  [ -s $W/clips/vp9-$s.webm ] || ffmpeg -nostdin -loglevel error -y -f lavfi -i $SRC -pix_fmt yuv420p -c:v libvpx-vp9 -deadline realtime -cpu-used 8 -b:v 2M $W/clips/vp9-$s.webm || echo "encoding vp9 $s failed"
done

cat > $W/session.sh <<'EOS'
#!/bin/bash
mutter --headless --wayland --no-x11 --wayland-display=o6n-test --virtual-monitor 1920x1080@60 > $W/logs/mutter.log 2>&1 &
M=$!
trap 'kill $M 2>/dev/null' EXIT
for i in $(seq 50); do [ -S $XDG_RUNTIME_DIR/o6n-test ] && break; sleep 0.2; done
[ -S $XDG_RUNTIME_DIR/o6n-test ] || { echo "mutter did not start:"; tail -5 $W/logs/mutter.log; exit 1; }
export WAYLAND_DISPLAY=o6n-test MOZ_ENABLE_WAYLAND=1 GDK_BACKEND=wayland

for x in $CODECS; do f=${x%:*}; c=${x#*:}
  GSK_RENDERER=ngl GST_DEBUG_NO_COLOR=1 GST_DEBUG="GST_ELEMENT_FACTORY:4,basesink:5" GST_DEBUG_FILE=$W/logs/showtime-$c.gst \
    timeout -k 5 14 showtime $V/$f > $W/logs/showtime-$c.err 2>&1
done

ff() { # name, clip, seconds
  P=$W/home/prof-$1; rm -rf "$P"; mkdir -p "$P"
  cat > "$P/user.js" <<'EOP'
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
  MOZ_LOG="timestamp,FFmpegVideo:5,Dmabuf:5" MOZ_LOG_FILE=$W/logs/ff-$1 timeout -k 5 $3 firefox -no-remote -profile "$P" "file://$2" > $W/logs/ff-$1.err 2>&1
  rm -rf "$P"
}
ff h264 $W/clips/h264.mp4 15; ff hevc $W/clips/hevc.mp4 15
for c in vp9 vp8 av1; do ff $c $V/$c.webm 15; done
for c in av1 vp9; do for s in $SIZES; do ff $c-$s $W/clips/$c-$s.webm 9; done; done
EOS
chmod +x $W/session.sh
env -u WAYLAND_DISPLAY -u DISPLAY -u DBUS_SESSION_BUS_ADDRESS HOME=$W/home XDG_RUNTIME_DIR=$W/run \
  XDG_CONFIG_HOME=$W/home/.config XDG_CACHE_HOME=$W/home/.cache XDG_DATA_HOME=$W/home/.local/share \
  GSETTINGS_BACKEND=memory dbus-run-session -- $W/session.sh

echo "== mutter"; grep -iE "renderer|gpu|fail|error" $W/logs/mutter.log | head -4 | cut -c1-160
echo "== Showtime: decoder element, sink, pictures rendered, late"
for x in $CODECS; do c=${x#*:}; g=$W/logs/showtime-$c.gst
  echo "$c: $(grep -aoE 'creating element "[a-z0-9]*(dec|paintablesink)[a-z0-9]*"' $g 2>/dev/null | cut -d'"' -f2 | sort -u | tr '\n' ' ')| rendered $(grep -ac 'rendering object' $g 2>/dev/null), late $(grep -aciE 'too late|dropped' $g 2>/dev/null)"
done
echo "== Firefox: V4L2 decoder, hardware/software starts, frames, Mesa pitch errors"
for n in h264 hevc vp9 vp8 av1 $(for c in av1 vp9; do for s in $SIZES; do echo $c-$s; done; done); do
  L=$(ls $W/logs/ff-$n.*moz_log 2>/dev/null); [ -n "$L" ] || { echo "$n: no log"; continue; }
  echo "$n: $(cat $L | grep -aoE 'V4L2 codec [a-z0-9_]+' | awk '{print $3}' | sort -u | tr '\n' ' ')hw $(cat $L | grep -ac 'IsHardwareAccelerated=true'), sw $(cat $L | grep -ac 'IsHardwareAccelerated=false') | V4L2 frames $(cat $L | grep -ac 'V4L2 Got one frame'), software frames $(cat $L | grep -a 'Got one frame' | grep -avc V4L2) | pitch errors $(grep -c 'WSI pitch' $W/logs/ff-$n.err), crash $(grep -c AbnormalShutdown $W/logs/ff-$n.err)"
done
