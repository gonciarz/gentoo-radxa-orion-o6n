#!/bin/bash
# Copyright 2026 The gentoo-radxa-orion-o6n authors
# SPDX-License-Identifier: GPL-2.0-only
# vpu-test-vlc: VLC without a window, default route (avcodec) and GStreamer route (gstdecode), on the VPU
# and, as a control, with software decoders. Compares the pictures VLC puts out with the CPU decoder of
# ffmpeg, frame by frame, and says where they differ. Writes no files.
#   bash tests/vpu-test-vlc.sh
#   other clips: SIZE=854x480 FILES="/path/a.webm /path/b.webm" bash tests/vpu-test-vlc.sh (one size per run)
cd "${VPU_CLIPS:-$HOME/vpu-test}/all" || exit 1
exec timeout -s KILL 560 python3 - <<'PY'
import hashlib, os, re, subprocess, sys
W, H = map(int, os.environ.get("SIZE", "1920x1080").split("x"))  # all FILES must have this size
n = W * H * 3 // 2
FILES = os.environ.get("FILES", "h264.mkv hevc.mkv vp9.webm vp8.webm av1.webm").split()
# MP4 without B-frames has no display times; VLC showed nothing before the ffmpeg keep-dts patch
FILES += [f for f in ("h264-nob.mp4", "e-h264.mp4") if os.path.exists(f) and "FILES" not in os.environ][:1]
NOV4L2 = ",".join("v4l2%sdec:0" % c for c in ("h264", "h265", "vp9", "vp8", "av1"))
ROUTES = [("default, VPU", [], {}),
          ("default, software (control)", ["--avcodec-hw=none"], {}),
          ("gstdecode, VPU", ["--codec=gstdecode,any"], {}),
          ("gstdecode, VPU, deinterlace off", ["--codec=gstdecode,any", "--deinterlace=0"], {}),
          ("gstdecode, software (control)", ["--codec=gstdecode,any"], {"GST_PLUGIN_FEATURE_RANK": NOV4L2})]

def rows(a, b, w, h):
    return [r for r in range(h) if a[r * w:r * w + w] != b[r * w:r * w + w]]

for f in FILES:
    ref = subprocess.run(["ffmpeg", "-nostdin", "-loglevel", "error", "-i", f, "-an", "-pix_fmt", "yuv420p",
                          "-f", "rawvideo", "-"], stdout=subprocess.PIPE).stdout
    src = [ref[i:i + n] for i in range(0, len(ref), n)]
    pos = {hashlib.md5(x).digest(): i for i, x in enumerate(src)}
    print(f"=== {f}: {len(src)} source pictures", flush=True)
    for name, opt, env in [r for r in ROUTES if not os.environ.get("ONLY") or os.environ["ONLY"] in r[0]]:
        # everything is read into memory first, so VLC is never held up
        p = subprocess.run(["timeout", "-s", "KILL", "40", "cvlc", "-I", "dummy", "-V", "yuv", "--yuv-file=/dev/stdout",
                            "--yuv-chroma=I420", "-A", "dummy", "--no-audio", "--no-drop-late-frames",
                            "--no-skip-frames", "--no-osd", "--no-video-title-show", "--play-and-exit", "-vv"] + opt + [f],
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                           env=dict(os.environ, GST_DEBUG="GST_ELEMENT_FACTORY:4", **env))
        log = p.stderr.decode("utf-8", "replace")
        dec = sorted(set(re.findall(r'creating element "(\w+dec)"|trying V4L2 decoder (\w+)|using video decoder module "(\w+)"', log)))
        dec = " ".join("".join(d) for d in dec)
        d = p.stdout
        i = d.find(b"\n") + 1
        got, total, bad = set(), 0, []
        while d[i:i + 5] == b"FRAME":
            i = d.find(b"\n", i) + 1
            b = d[i:i + n]
            i += n
            if len(b) < n:
                break
            h = hashlib.md5(b).digest()
            if h in pos:
                got.add(h)
            else:
                bad.append((total, b))
            total += 1
        print(f"{name:32s} [{dec}] exit {p.returncode}: {total} out, {len(got)}/{len(pos)} source pictures exact, {len(bad)} not exact", flush=True)
        if bad:
            k, b = bad[len(bad) // 2]
            best = min(range(len(src)), key=lambda j: sum(x != y for x, y in zip(b[:W * H:1999], src[j][:W * H:1999])))
            s = src[best]
            ry, ru, rv = rows(b, s, W, H), rows(b[W * H:], s[W * H:], W // 2, H // 2), rows(b[W * H * 5 // 4:], s[W * H * 5 // 4:], W // 2, H // 2)
            dy = [abs(x - y) for x, y in zip(b[:W * H], s[:W * H])]
            print(f"    picture {k}, nearest source {best}: rows that differ Y {len(ry)} ({ry[0] if ry else '-'}..{ry[-1] if ry else '-'}), "
                  f"U {len(ru)}, V {len(rv)}; luma pixels that differ {sum(x > 0 for x in dy)}, largest difference {max(dy)}", flush=True)
PY
