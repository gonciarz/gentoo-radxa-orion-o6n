#!/bin/bash
# Copyright 2026 The gentoo-radxa-orion-o6n authors
# SPDX-License-Identifier: GPL-2.0-only
# vpu-test-sizes: decode every codec at given picture sizes on the VPU and compare every frame with the
# CPU decoder; show the driver's stride and the speed. Clips are made in memory, no files are written.
#   bash tests/vpu-test-sizes.sh
#   CODECS may also name 10-bit clips: h264-10 hevc-10 vp9-10 av1-10 (GST=0 for those)
#   SIZES="3840x2160 7680x4320" FRAMES=30 bash tests/vpu-test-sizes.sh
exec timeout -s KILL 590 python3 - <<'PY'
import hashlib, os, re, subprocess, time
SIZES = os.environ.get("SIZES", "256x144 426x240 480x854 608x1080 640x360 854x480 1280x720 1920x1080").split()
CODECS = os.environ.get("CODECS", "h264 hevc vp9 vp8 av1").split()
FRAMES = os.environ.get("FRAMES", "60")
GST = os.environ.get("GST", "1") == "1"          # also decode to I420 through GStreamer
FF = ["ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error"]
ENC = {"h264": ["libx264", "-preset", "ultrafast"], "hevc": ["libx265", "-preset", "ultrafast", "-x265-params", "log-level=none"],
       "vp9": ["libvpx-vp9", "-deadline", "realtime", "-cpu-used", "8", "-row-mt", "1", "-tile-columns", "4", "-b:v", "0", "-crf", "36"],
       "vp8": ["libvpx", "-deadline", "realtime", "-cpu-used", "8", "-b:v", "20M"],
       "av1": ["libsvtav1", "-preset", "12", "-crf", "38", "-svtav1-params", "rc=0"]}
CPU = {"h264": "h264", "hevc": "hevc", "vp9": "vp9", "vp8": "libvpx", "av1": "libdav1d"}
GSTP = {"h264": "h264parse ! v4l2h264dec", "hevc": "h265parse ! v4l2h265dec", "vp9": "vp9parse ! v4l2vp9dec",
        "vp8": "v4l2vp8dec", "av1": "av1parse ! v4l2av1dec"}

def split(c):
    """codec name, 10-bit?"""
    return (c[:-3], True) if c.endswith("-10") else (c, False)


def run(cmd, data=None, t=200):
    try:
        p = subprocess.run(cmd, input=data, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=t)
        return p.returncode, p.stdout, p.stderr.decode("utf-8", "replace")
    except subprocess.TimeoutExpired:
        return "timeout", b"", "timeout"

def md5s(dec, clip, pix="yuv420p"):
    rc, o, e = run(FF + ["-c:v", dec, "-f", "matroska", "-i", "-", "-pix_fmt", pix, "-f", "framemd5", "-"], clip)
    return [l.split(",")[-1].strip() for l in o.decode().splitlines() if l and l[0] != "#"], rc, e

def fps(dec, clip, n):
    t = time.time()
    run(FF + ["-c:v", dec, "-f", "matroska", "-i", "-", "-f", "null", "-"], clip)
    return n / (time.time() - t)

for s in SIZES:
    w, h = map(int, s.split("x"))
    _, o, _ = run(["v4l2-ctl", "-d", "/dev/video0", "--try-fmt-video=width=%d,height=%d,pixelformat=NV12" % (w, h)])
    m = re.search(r"Bytes per Line\s*:\s*(\d+)", o.decode())
    b = int(m.group(1)) if m else 0
    print(f"=== {s}: NV12 stride {b}, divisible by 64: {'yes' if b and b % 64 == 0 else 'NO'}", flush=True)
    for name in CODECS:
        c, ten = split(name)
        pix = "yuv420p10le" if ten else "yuv420p"
        rc, clip, e = run(FF + ["-f", "lavfi", "-i", f"testsrc2=s={s}:r=30", "-frames:v", FRAMES, "-pix_fmt", pix,
                                "-c:v"] + ENC[c] + (["-profile:v", "2"] if ten and c == "vp9" else []) + ["-f", "matroska", "-"])
        if rc != 0 or len(clip) < 1000:
            print(f"{name:7s} clip could not be made: {e.strip().splitlines()[-1][:120] if e.strip() else rc}", flush=True)
            continue
        ref, _, _ = md5s("libvpx-vp9" if ten and c == "vp9" else CPU[c], clip, pix)
        got, rc, e = md5s(c + "_v4l2m2m", clip, pix)
        bad = sum(a != x for a, x in zip(ref, got)) + abs(len(ref) - len(got))
        line = f"{name:7s} {'SAME' if ref and not bad else 'DIFFERENT'}: CPU {len(ref)}, VPU {len(got)} frames, {bad} different"
        if bad:
            line += f" [{rc}: {e.strip().splitlines()[0][:110] if e.strip() else 'no message'}]"
        else:
            line += f" | VPU {fps(c + '_v4l2m2m', clip, len(ref)):.0f} fps, CPU {fps(CPU[c], clip, len(ref)):.0f} fps"
        if GST and not ten and w * h <= 1920 * 1080:
            rc, o, _ = run(["bash", "-c", f"gst-launch-1.0 -q fdsrc ! matroskademux ! {GSTP[c]} ! 'video/x-raw,format=I420' ! videoconvert ! 'video/x-raw,format=NV12' ! videoconvert ! 'video/x-raw,format=I420' ! fdsink"], clip)
            _, r, _ = run(FF + ["-c:v", CPU[c], "-f", "matroska", "-i", "-", "-pix_fmt", "yuv420p", "-f", "rawvideo", "-"], clip)
            n = w * h * 3 // 2
            line += f" | GStreamer YU12 output: {len(o) / max(1, len(r)):.2f} of the CPU's bytes"
            if w % 8 == 0 and h % 2 == 0 and len(o) == len(r):
                line += ", " + ("SAME" if o == r else "DIFFERENT")
        print(line, flush=True)
PY
