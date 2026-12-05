#!/bin/bash
# Copyright 2026 The gentoo-radxa-orion-o6n authors
# SPDX-License-Identifier: GPL-2.0-only
# vpu-test-gst: every VPU codec through GStreamer, decode and encode, compared with the CPU (ffmpeg).
# Writes no files. Run as a normal user: bash tests/vpu-test-gst.sh
cd "${VPU_CLIPS:-$HOME/vpu-test}/all" || exit 1
T="timeout -s KILL 120"
FF="$T ffmpeg -nostdin -hide_banner"
N="settb=1/30,setpts=N,setparams=range=tv:colorspace=unknown:color_primaries=unknown:color_trc=unknown,format=yuv420p"
J="settb=1/30,setpts=N,setparams=range=pc:colorspace=unknown:color_primaries=unknown:color_trc=unknown,format=yuvj420p"   # JPEG: full range
gst-launch-1.0 --version | head -1

echo "=== DECODE, exact codecs: checksum of the whole raw picture stream"
while read -r f n pipe; do
  [ -s "$f" ] || { echo "$n: $f missing"; continue; }
  a=$($T gst-launch-1.0 -q filesrc location=$f ! $pipe ! videoconvert ! video/x-raw,format=I420 ! fdsink 2>/dev/null | md5sum | cut -c1-12)
  c=$($T gst-launch-1.0 -q filesrc location=$f ! $pipe ! videoconvert ! video/x-raw,format=I420 ! fdsink 2>/dev/null | wc -c)
  b=$($FF -loglevel error -i $f -an -pix_fmt yuv420p -f rawvideo - | md5sum | cut -c1-12)
  echo "$n ($f): $((c/3110400)) frames, VPU $a, CPU $b, $([ "$a" = "$b" ] && echo SAME || echo DIFFERENT)"
done <<'L'
h264.mkv v4l2h264dec matroskademux ! h264parse ! v4l2h264dec
hevc.mkv v4l2h265dec matroskademux ! h265parse ! v4l2h265dec
vp9.webm v4l2vp9dec matroskademux ! vp9parse ! v4l2vp9dec
vp8.webm v4l2vp8dec matroskademux ! v4l2vp8dec
av1.webm v4l2av1dec matroskademux ! av1parse ! v4l2av1dec
L

echo "=== DECODE, codecs with allowed rounding: PSNR against the CPU picture"
while read -r f n pipe; do
  [ -s "$f" ] || { echo "$n: $f missing"; continue; }
S=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x $f | grep -oE '^[0-9]+x[0-9]+' | head -1)
  X=$N; [ $n = v4l2jpegdec ] && X=$J
  r=$($T gst-launch-1.0 -q filesrc location=$f ! $pipe ! video/x-raw,format=NV12 ! fdsink 2>/dev/null | $T ffmpeg -nostdin -hide_banner -f rawvideo -pix_fmt nv12 $([ $n = v4l2jpegdec ] && echo -color_range pc) -s $S -r 30 -i - -i $f -an -lavfi "[0:v]$X[a];[1:v]$X[b];[a][b]psnr=eof_action=endall" -f null - 2>&1 | grep -aoE 'frame= *[0-9]+|average:[0-9.inf]+|Invalid[^\n]*' | tail -2 | tr '\n' ' ')
  echo "$n ($f): $r"
done <<'L'
mpeg2.mkv v4l2mpeg2dec matroskademux ! mpegvideoparse ! v4l2mpeg2dec
mpeg4.mkv v4l2mpeg4dec matroskademux ! mpeg4videoparse ! v4l2mpeg4dec
h263.mkv v4l2h263dec matroskademux ! h263parse ! v4l2h263dec
mjpeg.mkv v4l2jpegdec matroskademux ! jpegparse ! v4l2jpegdec
L

echo "=== ENCODE, 1080p30, 90 frames: size and PSNR against the source (decoded on the CPU)"
# the driver ignores video_bitrate unless frame_level_rate_control_enable=1
SRC="testsrc2=s=1920x1080:r=30:d=3"
gen() { $FF -loglevel error -f lavfi -i $SRC -pix_fmt $1 -f rawvideo - ; }
enc() { # label, ffmpeg format, CPU decoder, input format, GStreamer tail
  local label=$1 c=$2 dec=$3 pf=$4 gf=$5 tail=$6 n r
  run() { gen $pf | $T gst-launch-1.0 -q fdsrc ! rawvideoparse format=$gf width=1920 height=1080 framerate=30/1 ! $tail ! fdsink 2>&1; }
  n=$(run | wc -c)
  if [ "$n" -lt 5000 ]; then echo "$label ($pf): FAILED: $(run | tr '\n' ' ' | cut -c1-400)"; return; fi
  r=$(run | $T ffmpeg -nostdin -hide_banner -f $c -c:v $dec -i - -f lavfi -i $SRC -lavfi "[0:v]$N[a];[1:v]$N[b];[a][b]psnr=eof_action=endall" -f null - 2>&1 | grep -aoE 'frame= *[0-9]+|average:[0-9.inf]+|Invalid[^\n]*' | tail -2 | tr '\n' ' ')
  echo "$label ($pf): $((n/1024)) KiB, $r"
}
for x in "nv12 nv12" "yuv420p i420"; do set -- $x
  enc "v4l2h264enc" h264 h264 $1 $2 'v4l2h264enc extra-controls=c,frame_level_rate_control_enable=1,video_bitrate=6000000 ! video/x-h264,level=(string)4.2 ! h264parse config-interval=-1 ! video/x-h264,stream-format=byte-stream'
  enc "v4l2h265enc" hevc hevc $1 $2 'v4l2h265enc extra-controls=c,frame_level_rate_control_enable=1,video_bitrate=6000000 ! h265parse config-interval=-1 ! video/x-h265,stream-format=byte-stream'
  enc "v4l2vp9enc" matroska vp9 $1 $2 'v4l2vp9enc extra-controls=c,frame_level_rate_control_enable=1,video_bitrate=6000000 ! matroskamux streamable=true'
  enc "v4l2vp8enc 20M" matroska libvpx $1 $2 'v4l2vp8enc extra-controls=c,frame_level_rate_control_enable=1,video_bitrate=20000000 ! matroskamux streamable=true'
done
F="$SRC,scale=out_range=pc,format=yuvj420p"
r=$($FF -loglevel error -f lavfi -i "$F" -f rawvideo - | $T gst-launch-1.0 -q fdsrc ! rawvideoparse format=i420 width=1920 height=1080 framerate=30/1 colorimetry=1:4:0:0 ! v4l2jpegenc ! fdsink 2>/dev/null | $FF -f mjpeg -i - -f lavfi -i "$F" -lavfi "[0:v]$J[a];[1:v]$J[b];[a][b]psnr=eof_action=endall" -f null - 2>&1 | grep -aoE 'frame= *[0-9]+|average:[0-9.inf]+' | tail -2 | tr '\n' ' ')
echo "v4l2jpegenc (full-range source, default quality): $r"
