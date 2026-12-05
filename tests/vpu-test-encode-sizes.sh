#!/bin/bash
# Copyright 2026 The gentoo-radxa-orion-o6n authors
# SPDX-License-Identifier: GPL-2.0-only
# vpu-test-encode-sizes: encode a test picture on the VPU at given sizes, decode it on the CPU and compare
# with the source; show the speed against a fast CPU encoder. Writes no files.
#   bash tests/vpu-test-encode-sizes.sh
T="timeout -s KILL 100"
FF="$T ffmpeg -nostdin -hide_banner"
N="settb=1/30,setpts=N,setparams=range=tv:colorspace=unknown:color_primaries=unknown:color_trc=unknown,format=yuv420p"
F=${FRAMES:-30}
for s in ${SIZES:-1280x720 1920x1080 3840x2160 7680x4320}; do
  px=$(( ${s%x*} * ${s#*x} )); br=$(( px * 3 ))        # 6 Mbit/s at 1080p, scaled with the picture
  echo "=== $s, $((br/1000000)) Mbit/s, $F frames"
  # the source itself costs time; measure it so the speeds can be read
  a=$(date +%s.%N); $FF -loglevel error -f lavfi -i testsrc2=s=$s:r=30 -frames:v $F -pix_fmt nv12 -f null -; b=$(date +%s.%N); src=$(echo "$b-$a" | bc)
  while read -r label enc fmt dec opt; do
    x() { $FF -loglevel error -f lavfi -i testsrc2=s=$s:r=30 -frames:v $F -pix_fmt ${PF:-nv12} -c:v $enc $opt -b:v $br -f $fmt - ; }
    case $enc in lib*) PF=yuv420p ;; *) PF=nv12 ;; esac
    a=$(date +%s.%N); n=$(x 2>/dev/null | wc -c); b=$(date +%s.%N)
    if [ "$n" -lt 1000 ]; then echo "$label: FAILED: $(x 2>&1 >/dev/null | tr -d '\0' | grep -aiE 'error|invalid|fail|unable|support' | head -1 | cut -c1-150)"; continue; fi
    r=$(x 2>/dev/null | $FF -f $fmt -c:v $dec -i - -f lavfi -i testsrc2=s=$s:r=30 -lavfi "[0:v]$N[a];[1:v]$N[b];[a][b]psnr=eof_action=endall:shortest=1" -f null - 2>&1 | grep -aoE 'frame= *[0-9]+|average:[0-9.inf]+' | tail -2 | tr '\n' ' ')
    echo "$label: $((n/1024)) KiB, $r| $(echo "scale=1; $F/($b-$a)" | bc) fps with the source, source alone $(echo "scale=0; $F/$src" | bc) fps"
  done <<'L'
VPU-H.264 h264_v4l2m2m h264 h264
VPU-HEVC hevc_v4l2m2m hevc hevc
VPU-VP9 vp9_v4l2m2m ivf vp9
VPU-VP8 vp8_v4l2m2m ivf libvpx
VPU-JPEG mjpeg_v4l2m2m mjpeg mjpeg
CPU-x264-veryfast libx264 h264 h264 -preset veryfast
L
done
