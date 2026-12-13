#!/bin/sh
# Follow-up: VP9/MJPEG encoders after reconfigure, POLLERR on looping streams, stride vs software.
S=${S:?set S to the work folder: t/ = inputs from gen.sh, bin/base, bin/new, bin/poll, bin/no11 = builds}
T=$S/t; B=$S/bin/base/ffmpeg; N=$S/bin/new/ffmpeg; P=$S/bin/poll/ffmpeg; X=$S/bin/no11/ffmpeg; G=/usr/bin/ffmpeg
Q="-hide_banner -nostdin -loglevel error"
RAW="-f rawvideo -pix_fmt yuv420p -s 1920x1080 -r 30 -i $T/src.yuv"
cd "${OUT:-.}" || exit 1
renice -n 19 -p $$ >/dev/null
echo "== start $(date +%T), load $(cut -d" " -f1-3 /proc/loadavg), emerge running: $(pgrep -c -f "^/usr/bin/python.*emerge")"
# reset colour tags on both sides: the VPU tags VP9 BT.709, and the implicit conversion costs ~20 dB
R="setparams=colorspace=unknown:color_trc=unknown:color_primaries=unknown"
psnr() { $G -hide_banner -nostdin -i $1 $RAW -frames:v 120 -lavfi "[0:v]$R,format=yuv420p,settb=1/30,setpts=N[a];[1:v]$R,settb=1/30,setpts=N[b];[a][b]psnr" -f null - 2>&1 |
    sed -n 's/.*PSNR y:\([0-9.inf]*\) u:\([0-9.inf]*\) v:\([0-9.inf]*\) average:\([0-9.inf]*\).*/y \1 u \2 v \3 avg \4/p'; }

echo "== 11/14/15 VP9 encoder, 120 frames 1080p, decoded by libvpx-vp9"
for b in X N; do
    eval bin=\$$b
    timeout -k 5 60 $bin $Q $RAW -c:v vp9_v4l2m2m -b:v 8M -y $b-vp9.ivf 2>$b-enc-err.txt
    n=$($G $Q -c:v libvpx-vp9 -i $b-vp9.ivf -f framemd5 - 2>vpx-err.txt | grep -vc '^#')
    echo "$b: encode exit $?, $(wc -l < $b-enc-err.txt) encoder error lines; libvpx-vp9 decodes $n of 120, $(wc -l < vpx-err.txt) error lines: $(sort vpx-err.txt | uniq -c | sort -rn | head -2 | tr '\n' ' ' | cut -c1-140) | $(psnr $b-vp9.ivf)"
done
echo "   frame sizes N (first 8): $(ffprobe -v error -show_packets -show_entries packet=size -of csv=p=0 N-vp9.ivf | head -8 | tr '\n' ' ')"
echo "   frame sizes X (first 8): $(ffprobe -v error -show_packets -show_entries packet=size -of csv=p=0 X-vp9.ivf | head -8 | tr '\n' ' ')"

echo "== 16 MJPEG encoder"
for o in "-q:v 3" "-q:v 10" "-quality 90" ""; do
    timeout -k 5 60 $N $Q $RAW -frames:v 120 -c:v mjpeg_v4l2m2m $o -y enc.avi 2>err.txt
    n=$($G $Q -i enc.avi -f framemd5 - 2>/dev/null | grep -vc '^#')
    echo "options '$o': exit $?, $(wc -l < err.txt) error lines, software decodes $n, $(stat -c %s enc.avi) bytes, color_range $(ffprobe -v error -select_streams v:0 -show_entries stream=color_range,pix_fmt -of csv=p=0 enc.avi) | $(psnr enc.avi)"
done
timeout -k 5 60 $G $Q $RAW -frames:v 120 -c:v mjpeg -q:v 3 -y sw.avi 2>/dev/null
echo "native mjpeg -q:v 3: $(stat -c %s sw.avi) bytes | $(psnr sw.avi)"
echo "== 16 MJPEG decoder against the software decoder"
timeout -k 5 60 $N $Q -c:v mjpeg_v4l2m2m -i $T/mjpeg.avi -frames:v 120 -vf format=yuv420p -y hw.y4m 2>err.txt
echo "hw decode: exit $?, $(wc -l < err.txt) error lines: $(head -c 120 err.txt)"
$G $Q -i $T/mjpeg.avi -frames:v 120 -vf format=yuv420p -y sw.y4m
echo "hw against software: $($G -hide_banner -nostdin -i hw.y4m -i sw.y4m -lavfi psnr -f null - 2>&1 | sed -n 's/.*PSNR \(y.*\)/\1/p')"
echo "frames: $($G $Q -i hw.y4m -f framemd5 - | grep -vc '^#')"

echo "== 09 POLLERR: base (B) and base + commit 09 only (P), 20 s limit"
for f in "hevc_v4l2m2m hevc-444.mkv" "vp9_v4l2m2m vp9-12.webm" "hevc_v4l2m2m hevc-12.mkv"; do
    set -- $f
    for b in B P; do
        eval bin=\$$b
        t0=$(date +%s.%N)
        timeout -k 5 20 $bin -hide_banner -nostdin -loglevel warning -c:v $1 -i $T/$2 -f null - 2>err.txt; r=$?
        printf '%s %-26s exit %3s, %5.1f s, %8s lines, POLLERR lines %s, top: %s\n' $b "$1 $2" $r \
            "$(echo "$(date +%s.%N) - $t0" | bc)" "$(wc -l < err.txt)" "$(grep -c POLLERR err.txt)" \
            "$(sed 's/0x[0-9a-f]*//g' err.txt | sort | uniq -c | sort -rn | head -3 | tr -s ' ' | tr '\n' '|' | cut -c1-260)"
    done
done

echo "== 10 stride_align: frame hashes against software, 854x480 HEVC"
$G $Q -c:v hevc -i $T/hevc-854.mkv -vf format=yuv420p -f framemd5 - | grep -v '^#' | awk -F, '{print $6}' > sw.txt
for a in 0 64 256; do
    timeout -k 5 60 $N $Q -c:v hevc_v4l2m2m -stride_align $a -i $T/hevc-854.mkv -vf format=yuv420p -f framemd5 - | grep -v '^#' | awk -F, '{print $6}' > a.txt
    echo "stride_align $a: $(wc -l < a.txt) frames, $(paste a.txt sw.txt | awk '$1==$2' | wc -l) identical to software ($(wc -l < sw.txt))"
done
echo "== end $(date +%T), load $(cut -d" " -f1-3 /proc/loadavg)"
