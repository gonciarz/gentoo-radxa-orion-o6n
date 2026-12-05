#!/bin/bash
# Copyright 2026 The gentoo-radxa-orion-o6n authors
# SPDX-License-Identifier: GPL-2.0-only
# vpu-test-clips: make the 1080p test clips the vpu-test-* scripts need, with CPU encoders.
# Existing files are kept. Run this first, as a normal user: bash tests/vpu-test-clips.sh
# Folder: $VPU_CLIPS (default ~/vpu-test), sub-folder "all".
set -u
D="${VPU_CLIPS:-$HOME/vpu-test}/all"
mkdir -p "$D" && cd "$D" || exit 1
SRC="testsrc2=s=1920x1080:r=30:d=10"
mk() { # file, options
  local f=$1; shift
  [ -s "$f" ] && { echo "kept $f"; return; }
  ffmpeg -nostdin -loglevel error -y -f lavfi -i "$SRC" "$@" "$f" && echo "made $f" || { rm -f "$f"; echo "FAILED $f"; }
}
mk h264.mkv -pix_fmt yuv420p -c:v libx264 -preset medium -b:v 6M
mk hevc.mkv -pix_fmt yuv420p -c:v libx265 -preset fast -b:v 6M -x265-params log-level=none
mk vp9.webm -pix_fmt yuv420p -c:v libvpx-vp9 -deadline realtime -cpu-used 5 -b:v 6M
mk vp8.webm -pix_fmt yuv420p -c:v libvpx -deadline realtime -cpu-used 5 -b:v 8M
mk av1.webm -pix_fmt yuv420p -c:v libsvtav1 -preset 8 -b:v 6M
mk mpeg2.mkv -pix_fmt yuv420p -c:v mpeg2video -b:v 12M
mk mpeg4.mkv -pix_fmt yuv420p -c:v mpeg4 -b:v 12M
mk h263.mkv -vf scale=704:576 -pix_fmt yuv420p -c:v h263 -b:v 4M
mk mjpeg.mkv -vf scale=out_range=pc -pix_fmt yuvj420p -c:v mjpeg -q:v 4
# MP4 without B-frames: no display times in the file, only decoding times
mk h264-nob.mp4 -pix_fmt yuv420p -c:v libx264 -preset medium -bf 0 -b:v 6M
ls -l | awk '{print $5, $9}'
