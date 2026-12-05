#!/bin/bash
# Copyright 2026 The gentoo-radxa-orion-o6n authors
# SPDX-License-Identifier: GPL-2.0-only
# vpu-test-ffmpeg: every VPU codec through ffmpeg, decode and encode, compared with the CPU.
# Writes no files. Run as a normal user: bash tests/vpu-test-ffmpeg.sh
cd "${VPU_CLIPS:-$HOME/vpu-test}/all" || exit 1
T="timeout -s KILL 120"
FF="ffmpeg -nostdin -hide_banner -loglevel error"
TIMEFORMAT='%R s, CPU %U+%S s'
qlist -Iv media-video/ffmpeg media-video/cix-vpu-driver; uname -r

echo "=== DECODE, exact codecs: frames / different frames, time"
while read -r f n sw; do
  [ -s "$f" ] || { echo "$n: $f missing"; continue; }
  a=$($T $FF -c:v ${n}_v4l2m2m -i $f -an -pix_fmt yuv420p -f framemd5 - 2>&1 | grep -v '^#' | awk -F, '{gsub(/ /,"",$6); print $6}')
  b=$($T $FF -c:v $sw -i $f -an -pix_fmt yuv420p -f framemd5 - 2>&1 | grep -v '^#' | awk -F, '{gsub(/ /,"",$6); print $6}')
  d=$(paste <(echo "$a") <(echo "$b") | awk '$1!=$2' | wc -l)
  tv=$( { time $T $FF -c:v ${n}_v4l2m2m -i $f -an -f null - ; } 2>&1 | tail -1)
  tc=$( { time $T $FF -c:v $sw -i $f -an -f null - ; } 2>&1 | tail -1)
  echo "$n ($f): VPU $(echo "$a" | wc -l), CPU $(echo "$b" | wc -l) frames, different: $d | VPU $tv | $sw $tc"
done <<'L'
h264.mkv h264 h264
hevc.mkv hevc hevc
vp9.webm vp9 libvpx-vp9
vp8.webm vp8 libvpx
av1.webm av1 libdav1d
L

echo "=== DECODE, codecs with allowed rounding: PSNR between VPU and CPU picture"
while read -r f n sw; do
  [ -s "$f" ] || { echo "$n: $f missing"; continue; }
  r=$($T ffmpeg -nostdin -hide_banner -c:v ${n}_v4l2m2m -i $f -c:v $sw -i $f -an -lavfi "[0:v]settb=1/30,setpts=N,setparams=range=pc:colorspace=bt709,format=yuvj420p[a];[1:v]settb=1/30,setpts=N,setparams=range=pc:colorspace=bt709,format=yuvj420p[b];[a][b]psnr" -f null - 2>&1 | grep -oE 'frame= *[0-9]+|average:[0-9.inf]+ min:[0-9.inf]+' | tail -2 | tr '\n' ' ')
  echo "$n ($f): $r"
done <<'L'
mpeg2.mkv mpeg2 mpeg2video
mpeg4.mkv mpeg4 mpeg4
h263.mkv h263 h263
mjpeg.mkv mjpeg mjpeg
L

echo "=== ENCODE, 1080p30, 90 frames: size and PSNR against the source (decoded on the CPU)"
SRC="testsrc2=s=1920x1080:r=30:d=3"
# reset the colour tags, or ffmpeg converts colours and the PSNR is wrong
N="settb=1/30,setpts=N,setparams=range=tv:colorspace=unknown:color_primaries=unknown:color_trc=unknown,format=yuv420p"
J="settb=1/30,setpts=N,setparams=range=pc:colorspace=unknown:color_primaries=unknown:color_trc=unknown,format=yuvj420p"
enc() { # label, container, CPU decoder, pixel format, encoder options
  local label=$1 c=$2 dec=$3 pf=$4; shift 4
  local n r
  n=$($T $FF -f lavfi -i $SRC -pix_fmt $pf "$@" -f $c - 2>/dev/null | wc -c)
  r=$($T $FF -f lavfi -i $SRC -pix_fmt $pf "$@" -f $c - 2>/dev/null | $T ffmpeg -nostdin -hide_banner -f $c -c:v $dec -i - -f lavfi -i $SRC -lavfi "[0:v]$N[a];[1:v]$N[b];[a][b]psnr=eof_action=endall" -f null - 2>&1 | grep -oE 'frame= *[0-9]+|average:[0-9.inf]+' | tail -2 | tr '\n' ' ')
  echo "$label ($pf): $((n/1024)) KiB, $r"
}
for pf in nv12 yuv420p; do
  enc "VPU H.264" h264 h264 $pf -c:v h264_v4l2m2m -b:v 6M
  enc "VPU HEVC" hevc hevc $pf -c:v hevc_v4l2m2m -b:v 6M
  enc "VPU VP9" ivf vp9 $pf -c:v vp9_v4l2m2m -b:v 6M
  enc "VPU VP8 20M" ivf libvpx $pf -c:v vp8_v4l2m2m -b:v 20M
  enc "VPU JPEG q90" mjpeg mjpeg $pf -c:v mjpeg_v4l2m2m -quality 90
done
enc "CPU libx264" h264 h264 yuv420p -c:v libx264 -b:v 6M
enc "CPU libx265" hevc hevc yuv420p -c:v libx265 -x265-params log-level=none -b:v 6M
enc "CPU libvpx-vp9 rt" ivf libvpx-vp9 yuv420p -c:v libvpx-vp9 -deadline realtime -cpu-used 5 -b:v 6M
enc "CPU libvpx 20M rt" ivf libvpx yuv420p -c:v libvpx -deadline realtime -cpu-used 5 -b:v 20M

echo "=== VP9 from the VPU encoder, decoded by libvpx (90 frames, 0 errors expected)"
$T $FF -f lavfi -i $SRC -pix_fmt nv12 -c:v vp9_v4l2m2m -b:v 6M -f ivf - | $T ffmpeg -nostdin -hide_banner -max_error_rate 1 -f ivf -c:v libvpx-vp9 -i - -f null - 2>&1 | grep -aoE 'frame= *[0-9]+|Corrupt frame detected|Bitstream not supported' | sort | uniq -c | sort -rn | head -4
echo "=== VP8 from the VPU encoder, decoded by ffmpeg's own vp8 with threads"
enc "VPU VP8 20M, vp8 decoder" ivf vp8 nv12 -c:v vp8_v4l2m2m -b:v 20M

