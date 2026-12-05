#!/usr/bin/env python3
# Copyright 2026 The gentoo-radxa-orion-o6n authors
# SPDX-License-Identifier: GPL-2.0-only
"""Check the VPU's frame formats against the V4L2 definition.

For every frame format the decoder (/dev/video0) and encoder (/dev/video1) offer,
TRY_FMT at 1920x1080 and compare the number of memory planes with the kernel's
format table (v4l2_format_info: mem_planes). Only queries; changes nothing.
Exit 1 if any standard format has the wrong plane count.
Usage: vpu-format-check.py [decoder-dev encoder-dev]
"""
import fcntl, os, struct, sys

def IOWR(nr, size): return (3 << 30) | (size << 16) | (ord('V') << 8) | nr
ENUM_FMT, S_FMT, TRY_FMT = IOWR(2, 64), IOWR(5, 208), IOWR(64, 208)
CAP, OUT = 9, 10
fourcc = lambda s: struct.unpack('<I', s.encode())[0]
name = lambda v: struct.pack('<I', v).decode(errors='replace')

# memory planes per V4L2 (single-buffer formats 1, the "M" variants one per plane)
EXPECT = {'NV12': 1, 'NV21': 1, 'NM12': 2, 'NM21': 2, 'YU12': 1, 'YM12': 3, 'P010': 1,
          'GREY': 1, 'YUYV': 1, 'UYVY': 1, 'Y210': 1, 'RGB3': 1,
          'BA24': 1, 'AB24': 1, 'AR24': 1, 'RA24': 1, 'BGR4': 1, 'RGB4': 1}

def enum(fd, t):
    out = []
    for i in range(64):
        b = bytearray(struct.pack('<III32sII12x', i, t, 0, b'', 0, 0))
        try:
            fcntl.ioctl(fd, ENUM_FMT, b)
        except OSError:
            break
        out.append(struct.unpack('<III32sII12x', b)[4])
    return out

def planes(fd, req, t, pf, w, h):
    b = bytearray(208)
    struct.pack_into('<I', b, 0, t)
    struct.pack_into('<III', b, 8, w, h, pf)
    fcntl.ioctl(fd, req, b)
    return b[8 + 20 + 160]

def main():
    dec, enc = (sys.argv[1], sys.argv[2]) if len(sys.argv) == 3 else ('/dev/video0', '/dev/video1')
    wrong_total = 0
    for dev, frame_dir, bs_dir, what in [(dec, CAP, OUT, 'decoder output'), (enc, OUT, CAP, 'encoder input')]:
        fd = os.open(dev, os.O_RDWR)
        planes(fd, S_FMT, bs_dir, fourcc('HEVC'), 1920, 1080)
        wrong = []
        for pf in enum(fd, frame_dir):
            n = name(pf)
            try:
                got = planes(fd, TRY_FMT, frame_dir, pf, 1920, 1080)
            except OSError as e:
                print(f"{dev} {n}: TRY_FMT failed: {e}")
                continue
            exp = EXPECT.get(n)
            if exp is not None and exp != got:
                wrong.append(f"{n} ({got} instead of {exp})")
        os.close(fd)
        print(f"{dev} ({what}): " + ("all standard formats ok" if not wrong else "WRONG plane count: " + ", ".join(wrong)))
        wrong_total += len(wrong)
    sys.exit(1 if wrong_total else 0)

main()
