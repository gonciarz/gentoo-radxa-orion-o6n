#!/usr/bin/env python3
# Copyright 2026 The gentoo-radxa-orion-o6n authors
# SPDX-License-Identifier: GPL-2.0-only
"""video-compare: how similar are two videos, frame by frame? Needs only ffmpeg and Python.

  video-compare.py REFERENCE TEST [options]

REFERENCE and TEST are files, or a generated picture: "lavfi:testsrc2=s=1920x1080:r=30" (use --frames).

  --ref-dec NAME    ffmpeg decoder for REFERENCE, for example h264 (CPU)
  --test-dec NAME   ffmpeg decoder for TEST, for example h264_v4l2m2m (VPU)
  --frames N        compare only the first N frames
  --full-range      treat both as full range (JPEG / MJPEG)
  --per-frame       print the PSNR of every frame

It reports:
  frames     how many frames each side has
  exact      how many frames are identical, byte for byte, and which reference frames never appear
  PSNR       similarity in dB, per plane and average; inf = identical, 40 dB and more = hard to see
  SSIM       structural similarity; 1.0 = identical
  worst      the frame with the lowest PSNR
Exit code: 0 identical, 1 different, 2 could not compare.

The colour tags of both sides are reset first. Otherwise ffmpeg converts colours between different
tags, and a perfect picture looks bad (22 dB instead of 42 dB).
"""
import argparse
import re
import subprocess
import sys

FF = ["ffmpeg", "-nostdin", "-hide_banner"]


def source(name, dec, frames):
    a = ["-c:v", dec] if dec else []
    if name.startswith("lavfi:"):
        a = ["-f", "lavfi"]
        name = name[6:]
    if frames:
        a += ["-t", "100000"]
    return a + ["-i", name]


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("reference")
    p.add_argument("test")
    p.add_argument("--ref-dec")
    p.add_argument("--test-dec")
    p.add_argument("--frames", type=int, default=0)
    p.add_argument("--full-range", action="store_true")
    p.add_argument("--per-frame", action="store_true")
    o = p.parse_args()
    if (o.reference.startswith("lavfi:") or o.test.startswith("lavfi:")) and not o.frames:
        sys.exit("a generated picture has no end: add --frames N")

    rng, fmt = ("pc", "yuvj420p") if o.full_range else ("tv", "yuv420p")
    reset = (f"settb=1/1000,setpts=N*40,setparams=range={rng}:colorspace=unknown:"
             f"color_primaries=unknown:color_trc=unknown,format={fmt}")
    limit = ["-frames:v", str(o.frames)] if o.frames else []

    def sums(name, dec):
        r = subprocess.run(FF + ["-loglevel", "error"] + source(name, dec, o.frames) + ["-an", "-vf", reset] + limit +
                           ["-f", "framemd5", "-"], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        rows = [x.split(",") for x in r.stdout.decode().splitlines() if x and x[0] != "#"]
        err = r.stderr.decode("utf-8", "replace").strip().splitlines()
        return [(int(x[4]), x[5].strip()) for x in rows], err

    ref, e1 = sums(o.reference, o.ref_dec)
    test, e2 = sums(o.test, o.test_dec)
    for n, e in (("reference", e1), ("test", e2)):
        if e:
            print(f"messages while decoding the {n} ({len(e)}): {e[0][:160]}")
    print(f"frames     reference {len(ref)}, test {len(test)}")
    if not ref or not test:
        print("nothing to compare")
        return 2
    if ref[0][0] != test[0][0]:
        print("the pictures have different sizes; scale one of them first")
        return 2

    same = sum(a == b for a, b in zip(ref, test))
    have = {h for _, h in test}
    missing = [i for i, (_, h) in enumerate(ref) if h not in have]
    known = {h for _, h in ref}
    extra = sum(h not in known for _, h in test)
    print(f"exact      {same} of {len(ref)} frames identical at the same position; "
          f"{len(ref) - len(missing)} of {len(ref)} reference frames appear somewhere; {extra} test frames match none")
    if missing and len(missing) < len(ref):
        print(f"missing    {len(missing)} reference frames, first: {missing[:10]}")
    if same == len(ref) == len(test):
        print("result     IDENTICAL")
        return 0

    flt = (f"[0:v]{reset},split[a1][a2];[1:v]{reset},split[b1][b2];"
           "[a1][b1]psnr=stats_file=-:eof_action=endall[x];[a2][b2]ssim=eof_action=endall[y];[y]nullsink")
    r = subprocess.run(FF + ["-loglevel", "info"] + source(o.test, o.test_dec, o.frames) +
                       source(o.reference, o.ref_dec, o.frames) + ["-an", "-lavfi", flt, "-map", "[x]"] + limit +
                       ["-f", "null", "-"], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    log = r.stderr.decode("utf-8", "replace")
    per = [(int(m.group(1)), float(m.group(2))) for m in
           re.finditer(r"^n:(\d+) .*?psnr_avg:([0-9.inf]+)", r.stdout.decode("utf-8", "replace"), re.M)]
    m = re.search(r"PSNR y:(\S+) u:(\S+) v:(\S+) average:(\S+) min:(\S+)", log)
    if not m:
        print("no PSNR result: " + (log.strip().splitlines() or ["?"])[-1][:160])
        return 2
    print(f"PSNR       Y {float(m[1]):.2f}  U {float(m[2]):.2f}  V {float(m[3]):.2f}  average {float(m[4]):.2f} dB, over {len(per)} frames")
    m = re.search(r"SSIM .*?All:([0-9.]+)", log)
    if m:
        print(f"SSIM       {float(m[1]):.5f}")
    if per:
        w = min(per, key=lambda x: x[1])
        print(f"worst      frame {w[0] - 1}: {w[1]:.2f} dB")
        low = [n - 1 for n, v in per if v < 30]
        if low:
            print(f"below 30   {len(low)} frames, first: {low[:10]}  (below 30 dB over many frames is usually a "
                  "fault or a comparison problem, not compression)")
    if o.per_frame:
        for n, v in per:
            print(f"  frame {n - 1}: {v:.2f} dB")
    print("result     DIFFERENT")
    return 1


sys.exit(main())
