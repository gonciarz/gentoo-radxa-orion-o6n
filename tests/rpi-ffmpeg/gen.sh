#!/bin/sh
# Test inputs: 10 s of testsrc2 (300 frames at 30 fps), keyframe every 128 frames.
set -e
cd "$1"
G="ffmpeg -hide_banner -loglevel error -y"
SRC="-f lavfi -i testsrc2=size=1920x1080:rate=30:duration=10"
X265="-c:v libx265 -preset ultrafast -x265-params log-level=none:keyint=128"
$G $SRC -pix_fmt yuv420p     -c:v libx264 -preset ultrafast -g 128 -bf 0 h264.mp4
$G $SRC -pix_fmt yuv420p10le -c:v libx264 -preset ultrafast -g 128 h264-10.mkv
$G $SRC -pix_fmt yuv420p     $X265 hevc.mkv
$G $SRC -pix_fmt yuv420p10le $X265 hevc-10.mkv
$G $SRC -pix_fmt yuv420p12le $X265 hevc-12.mkv
$G $SRC -pix_fmt yuv444p     $X265 hevc-444.mkv
$G -f lavfi -i testsrc2=size=854x480:rate=30:duration=2 -pix_fmt yuv420p $X265 hevc-854.mkv
$G $SRC -pix_fmt yuv420p     -c:v libvpx-vp9 -deadline realtime -cpu-used 8 -g 128 vp9.webm
$G -i vp9.webm -c copy vp9.mp4
$G $SRC -pix_fmt yuv420p10le -c:v libvpx-vp9 -deadline realtime -cpu-used 8 -g 128 -profile:v 2 vp9-10.webm
$G $SRC -pix_fmt yuv420p12le -c:v libvpx-vp9 -deadline realtime -cpu-used 8 -g 128 -profile:v 2 vp9-12.webm
$G $SRC -pix_fmt yuv420p     -c:v libvpx -deadline realtime -cpu-used 8 -g 128 vp8.webm
$G $SRC -pix_fmt yuv420p     -c:v libsvtav1 -preset 12 -g 128 -svtav1-params svt-log-level=0 av1.webm
$G $SRC -pix_fmt yuv420p10le -c:v libsvtav1 -preset 12 -g 128 -svtav1-params svt-log-level=0 av1-10.webm
$G -i av1.webm -c copy av1.mp4
$G $SRC -pix_fmt yuvj420p    -c:v mjpeg -q:v 3 mjpeg.avi
$G $SRC -frames:v 120 -pix_fmt yuv420p -f rawvideo src.yuv
ls -la
