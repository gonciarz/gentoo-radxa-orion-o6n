#!/bin/sh
# rpi-ffmpeg test/9.0.3/main without (B) and with (N) the 16 commits, on the CIX P1 VPU.
# Reference: the system ffmpeg's software codecs (G). Run from an empty output folder.
S=${S:?set S to the work folder: t/ = inputs from gen.sh, bin/base, bin/new, bin/poll, bin/no11 = builds}
T=$S/t
B=$S/bin/base/ffmpeg
N=$S/bin/new/ffmpeg
P=$S/bin/poll/ffmpeg
G=/usr/bin/ffmpeg
Q="-hide_banner -nostdin -loglevel error"
RAW="-f rawvideo -pix_fmt yuv420p -s 1920x1080 -r 30 -i $T/src.yuv"
cd "${OUT:-.}" || exit 1
renice -n 19 -p $$ >/dev/null
echo "== start $(date +%T), load $(cut -d" " -f1-3 /proc/loadavg), emerge running: $(pgrep -c -f "^/usr/bin/python.*emerge" )"

md5s() { # BIN DECODER FILE PIXFMT  -> one md5 per frame
    timeout -k 5 120 $1 $Q -c:v $2 -i $3 -an -vf format=$4 -f framemd5 - 2>/dev/null | grep -v '^#' | awk -F, '{print $6}'
}
cmp_dec() { # LABEL BIN DECODER FILE PIXFMT REFDECODER
    md5s $2 $3 $4 $5 > a.txt
    md5s $G $6 $4 $5 > r.txt
    same=$(paste a.txt r.txt | awk '$1==$2' | wc -l)
    printf '%-34s %4s frames, %4s identical to software (%s frames)\n' "$1" "$(wc -l < a.txt)" "$same" "$(wc -l < r.txt)"
}
# reset colour tags on both sides: the VPU tags VP9 BT.709, and the implicit conversion costs ~20 dB
R="setparams=colorspace=unknown:color_trc=unknown:color_primaries=unknown"
psnr() { # FILE  -> average PSNR against the source, first 120 frames
    $G -hide_banner -nostdin -i $1 $RAW -frames:v 120 -lavfi "[0:v]$R,format=yuv420p,settb=1/30,setpts=N[a];[1:v]$R,settb=1/30,setpts=N[b];[a][b]psnr" -f null - 2>&1 |
        sed -n 's/.*PSNR y:\([0-9.inf]*\) u:\([0-9.inf]*\) v:\([0-9.inf]*\) average:\([0-9.inf]*\).*/y \1 u \2 v \3 avg \4/p'
}
frames_sw() { # FILE  -> frames a software decoder gets, and its error lines
    n=$($G $Q -i $1 -f framemd5 - 2>sw-err.txt | grep -vc '^#')
    echo "$n frames by software, $(wc -l < sw-err.txt) error lines"
}

echo "== 02 AV1 extradata (av1C from WebM/MP4)"
for f in av1.webm av1.mp4; do
    cmp_dec "B av1_v4l2m2m $f" $B av1_v4l2m2m $T/$f yuv420p libdav1d
    cmp_dec "N av1_v4l2m2m $f" $N av1_v4l2m2m $T/$f yuv420p libdav1d
done

echo "== 03 VP9 with a vpcC record as extradata (API, like Firefox)"
for b in base new; do
    printf '%-5s %s\n' $b "$(timeout -k 5 60 $S/bin/$b/apitest $T/vp9.webm vp9_v4l2m2m vpcc)"
done
echo "   without extradata: $(timeout -k 5 60 $S/bin/new/apitest $T/vp9.webm vp9_v4l2m2m)"

echo "== 04 packets with DTS but no PTS (API, like VLC for MP4 without ctts)"
for b in base new; do
    printf '%-5s %s\n' $b "$(timeout -k 5 60 $S/bin/$b/apitest $T/h264.mp4 h264_v4l2m2m nopts)"
done

echo "== 05 10-bit (P010)"
for x in "hevc_v4l2m2m hevc-10.mkv hevc" "h264_v4l2m2m h264-10.mkv h264" "vp9_v4l2m2m vp9-10.webm libvpx-vp9" "av1_v4l2m2m av1-10.webm libdav1d"; do
    set -- $x
    cmp_dec "B $1 $2" $B $1 $T/$2 yuv420p10le $3
    cmp_dec "N $1 $2" $N $1 $T/$2 yuv420p10le $3
done
echo "-- 8-bit, unchanged"
for x in "hevc_v4l2m2m hevc.mkv hevc" "h264_v4l2m2m h264.mp4 h264" "vp9_v4l2m2m vp9.webm libvpx-vp9" "vp8_v4l2m2m vp8.webm libvpx"; do
    set -- $x
    cmp_dec "N $1 $2" $N $1 $T/$2 yuv420p $3
done

echo "== 05 John's conform output (-no_cvt_hw, DRM_PRIME frames) against the native software decoder"
for f in hevc.mkv hevc-10.mkv; do
    hw=$(timeout -k 5 120 $N $Q -no_cvt_hw -c:v hevc_v4l2m2m -i $T/$f -f conform - 2>/dev/null | md5sum | cut -c1-12)
    sw=$(timeout -k 5 300 $N $Q -c:v hevc -i $T/$f -f conform - 2>/dev/null | md5sum | cut -c1-12)
    echo "$f: VPU $hw, software $sw"
done

echo "== 07/08 unsupported streams (B with a 20 s limit)"
for x in "hevc_v4l2m2m hevc-12.mkv" "hevc_v4l2m2m hevc-444.mkv" "vp9_v4l2m2m vp9-12.webm"; do
    set -- $x
    for b in B N; do
        eval bin=\$$b
        t0=$(date +%s.%N)
        n=$(timeout -k 5 20 $bin $Q -c:v $1 -i $T/$2 -f framemd5 - 2>err.txt | grep -vc '^#'); r=$?
        printf '%s %-26s %3s frames, %5.1f s, %s error lines: %s\n' $b "$1 $2" "$n" \
            "$(echo "$(date +%s.%N) - $t0" | bc)" "$(wc -l < err.txt)" "$(sort err.txt | uniq -c | sort -rn | head -1 | cut -c1-90)"
    done
done

echo "== 09 POLLERR alone: B + commit 09 only (P), HEVC 12-bit, 20 s limit"
t0=$(date +%s.%N)
n=$(timeout -k 5 20 $P $Q -c:v hevc_v4l2m2m -i $T/hevc-12.mkv -f framemd5 - 2>err.txt | grep -vc '^#')
printf 'P %3s frames, %5.1f s, %s error lines: %s\n' "$n" "$(echo "$(date +%s.%N) - $t0" | bc)" \
    "$(wc -l < err.txt)" "$(sort err.txt | uniq -c | sort -rn | head -2 | tr '\n' ' ' | cut -c1-160)"

echo "== 10 stride_align, 854x480 HEVC"
for a in 0 64 256; do
    timeout -k 5 60 $N -hide_banner -nostdin -loglevel debug -c:v hevc_v4l2m2m -stride_align $a -i $T/hevc-854.mkv \
        -vf format=yuv420p -f framemd5 frames-$a.txt 2>dbg-$a.txt
    printf 'stride_align %3s: %s frames, md5 of all frames %s, %s\n' $a "$(grep -vc '^#' frames-$a.txt)" \
        "$(grep -v '^#' frames-$a.txt | md5sum | cut -c1-12)" \
        "$(grep -oiE '(bytesperline|stride)[^,]*[0-9]+' dbg-$a.txt | sort | uniq -c | tr '\n' ' ' | cut -c1-150)"
done
md5s $G hevc $T/hevc-854.mkv yuv420p | md5sum | sed 's/^\(.\{12\}\).*/software: \1/'

echo "== 11-15 encoders, 120 frames 1080p"
for b in B N; do
    eval bin=\$$b
    timeout -k 5 60 $bin $Q $RAW -c:v hevc_v4l2m2m -b:v 8M -y $b-hevc.mkv 2>$b-hevc-mkv-err.txt
    echo "$b hevc_v4l2m2m to Matroska: exit $?, $(head -c 150 $b-hevc-mkv-err.txt | tr '\n' ' ') | $(frames_sw $b-hevc.mkv) | $(psnr $b-hevc.mkv)"
    for c in h264 hevc; do
        timeout -k 5 60 $bin $Q $RAW -c:v ${c}_v4l2m2m -b:v 8M -g 60 -y $b-out.$c 2>/dev/null
        k=$(ffprobe -v error -show_frames -show_entries frame=key_frame,pict_type -of csv=p=0 $b-out.$c | sort | uniq -c | tr '\n' ' ')
        echo "$b ${c}_v4l2m2m raw (-g 60): $(frames_sw $b-out.$c) | key,type: $k| $(psnr $b-out.$c)"
    done
    timeout -k 5 60 $bin $Q $RAW -c:v vp8_v4l2m2m -b:v 8M -y $b-vp8.ivf 2>/dev/null
    n=$($G $Q -c:v libvpx -i $b-vp8.ivf -f framemd5 - 2>vpx-err.txt | grep -vc '^#')
    echo "$b vp8_v4l2m2m: libvpx decodes $n frames, $(wc -l < vpx-err.txt) error lines"
done
timeout -k 5 60 $N $Q $RAW -c:v vp9_v4l2m2m -b:v 8M -y N-vp9.ivf 2>/dev/null
n=$($G $Q -c:v libvpx-vp9 -i N-vp9.ivf -f framemd5 - 2>vpx-err.txt | grep -vc '^#')
echo "N vp9_v4l2m2m: libvpx-vp9 decodes $n frames, $(wc -l < vpx-err.txt) error lines | $(psnr N-vp9.ivf)"
echo "   data_offset of the encoder's buffers: $(timeout -k 5 60 $N -hide_banner -nostdin -loglevel trace $RAW -frames:v 5 -c:v vp9_v4l2m2m -f null - 2>&1 | grep -oiE 'data_offset[^,]*' | sort | uniq -c | head -3 | tr '\n' ' ')"

echo "== 06 NV12 input to the encoder"
for b in B N; do
    eval bin=\$$b
    for p in yuv420p nv12; do
        timeout -k 5 60 $bin $Q $RAW -vf format=$p -c:v h264_v4l2m2m -b:v 8M -y $b-$p.h264 2>/dev/null
        echo "$b h264_v4l2m2m from $p: $(psnr $b-$p.h264)"
    done
done

echo "== 16 MJPEG"
timeout -k 5 60 $N $Q $RAW -c:v mjpeg_v4l2m2m -q:v 3 -y N-mjpeg.avi 2>err.txt
echo "encode -q:v 3: exit $?, $(frames_sw N-mjpeg.avi) | $(psnr N-mjpeg.avi)"
timeout -k 5 60 $N $Q $RAW -c:v mjpeg -q:v 3 -y sw-mjpeg.avi 2>/dev/null
echo "   native mjpeg -q:v 3 for comparison: $(psnr sw-mjpeg.avi)"
timeout -k 5 60 $N $Q -c:v mjpeg_v4l2m2m -i $T/mjpeg.avi -vf format=yuv420p -frames:v 120 -y hw-dec.y4m 2>err.txt
echo "decode mjpeg.avi: exit $?, $(frames_sw hw-dec.y4m) | $(psnr hw-dec.y4m) $(head -c 100 err.txt)"
$G $Q -i $T/mjpeg.avi -vf format=yuv420p -frames:v 120 -y sw-dec.y4m
echo "   software decode of the same file: $(psnr sw-dec.y4m)"
echo "== end $(date +%T), load $(cut -d" " -f1-3 /proc/loadavg), emerge running: $(pgrep -c -f "^/usr/bin/python.*emerge")"
