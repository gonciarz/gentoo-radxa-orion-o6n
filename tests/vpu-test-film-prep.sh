#!/bin/bash
# Copyright 2026 The gentoo-radxa-orion-o6n authors
# SPDX-License-Identifier: GPL-2.0-only
# vpu-test-film-prep: a real film scene in 4K and 2560x1440 at 60 pictures per second, in several codecs.
# Big Buck Bunny, (c) Blender Foundation, CC BY 3.0, https://peach.blender.org (download: 670 MB).
# Run as a normal user: bash tests/vpu-test-film-prep.sh
# Then play it in the apps:
#   PRESET="film-h264.mp4 film-hevc.mp4 film-hevc10.mp4 film-vp9.webm film-av1.webm" FPS=60 SECS=30 bash tests/vpu-test-apps-big.sh
#   at 2560x1440: PRESET="film-h264-1440.mp4 film-hevc-1440.mp4 film-hevc10-1440.mp4 film-vp9-1440.webm film-av1-1440.webm"
# With SECS=30 every player also reports its CPU; add CRHW=0 FFHW=0 VLCHW=0 GSTHW=0 for the same in software.
# Files: /tmp/o6n-fftest/film (the film) and /tmp/o6n-fftest/big (the scenes). Existing files are kept.
set -u
exec 9> /tmp/o6n-fftest.lock; flock -n 9 || { echo "an app test is running; try again later"; exit 1; }
W=/tmp/o6n-fftest; F=$W/film; mkdir -p $F $W/big; cd $F || exit 1
URL=https://download.blender.org/demo/movies/BBB/bbb_sunflower_2160p_60fps_normal.mp4.zip
START=${START:-270}; SECS=${SECS:-30}
if [ ! -s film.mp4 ]; then
  curl -fL --retry 3 -sS -o film.zip "$URL" || { echo "download failed"; exit 1; }
  python3 -I - <<'PY'
import shutil, zipfile
z = zipfile.ZipFile("film.zip")
n = [x for x in z.namelist() if x.endswith(".mp4")][0]
with z.open(n) as a, open("film.mp4", "wb") as b:
    shutil.copyfileobj(a, b, 1 << 22)
print("unpacked", n)
PY
  rm -f film.zip
fi
ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,profile,width,height,avg_frame_rate,bit_rate,has_b_frames:format=duration -of default=nw=1 film.mp4 | tr '\n' ' '; echo
E="ffmpeg -nostdin -loglevel error -y"
mk() { # file, seconds it took, options
  local f=$1; shift
  [ -s $W/big/$f ] && return
  local a=$(date +%s); "$@" $W/big/$f 2>/dev/null || { echo "FAILED $f"; rm -f $W/big/$f; return; }
  echo "made $f in $(( $(date +%s) - a )) s"
}
# the original stream of the scene, uncut quality (starts at the key frame before START)
mk film-h264.mp4 $E -ss $START -i film.mp4 -t $SECS -map 0:v:0 -an -c copy -movflags +faststart
S=$W/big/film-h264.mp4
mk film-hevc.mp4 $E -i $S -c:v libx265 -preset superfast -b:v 25M -x265-params log-level=none -tag:v hvc1 -movflags +faststart
mk film-hevc10.mp4 $E -i $S -pix_fmt yuv420p10le -c:v libx265 -preset superfast -b:v 25M -x265-params log-level=none -tag:v hvc1 -movflags +faststart
mk film-vp9.webm $E -i $S -c:v libvpx-vp9 -deadline realtime -cpu-used 7 -row-mt 1 -tile-columns 4 -b:v 25M
mk film-av1.webm $E -i $S -c:v libsvtav1 -preset 10 -b:v 20M
# the same scene at 2560x1440, a usual desktop screen
Z="-vf scale=2560:1440:flags=lanczos"
mk film-h264-1440.mp4 $E -i $S $Z -c:v libx264 -preset veryfast -b:v 16M -movflags +faststart
mk film-hevc-1440.mp4 $E -i $S $Z -c:v libx265 -preset superfast -b:v 12M -x265-params log-level=none -tag:v hvc1 -movflags +faststart
mk film-hevc10-1440.mp4 $E -i $S $Z -pix_fmt yuv420p10le -c:v libx265 -preset superfast -b:v 12M -x265-params log-level=none -tag:v hvc1 -movflags +faststart
mk film-vp9-1440.webm $E -i $S $Z -c:v libvpx-vp9 -deadline realtime -cpu-used 7 -row-mt 1 -tile-columns 3 -b:v 12M
mk film-av1-1440.webm $E -i $S $Z -c:v libsvtav1 -preset 10 -b:v 10M
for f in $W/big/film-*; do echo "$(basename $f): $(ffprobe -v error -count_packets -select_streams v:0 -show_entries stream=codec_name,pix_fmt,nb_read_packets -of csv=p=0 $f), $(du -h $f | cut -f1)"; done
