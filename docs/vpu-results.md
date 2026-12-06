# Results

Measured in December 2026 on a Radxa Orion O6N: kernel 7.3.6, `cix-vpu-driver` 1.0.2, ffmpeg 8.1.3, GStreamer 1.26.11, VLC 3.0.24, Showtime 50.1.1, Firefox 161.0, ungoogled-chromium 158.0.8127.107, all with the patches from this repository. Showtime ran with `GSK_RENDERER=ngl`, before its patch ([why](vpu-setup.md#showtime)). The method: [vpu-testing.md](vpu-testing.md).

**Exact** means that every picture is identical, byte for byte, to the CPU decoder's. **dB** is PSNR; above about 40 dB, differences are hard to see.

## Decoding, 1080p

| Codec | ffmpeg | GStreamer | VLC | Showtime | Firefox | Chromium |
|---|---|---|---|---|---|---|
| H.264 | exact | exact | exact | 300 of 300 shown | 300 of 300 | 180 of 180 decoded, same as software (62 dB) |
| HEVC | exact | exact | exact | 300 of 300 shown | 300 of 300 | 180 of 180 decoded, same as software (74 dB) ¹ |
| VP9 | exact | exact | exact | 300 of 300 shown | 300 of 300 | 180 of 180 decoded, same as software (62 dB) |
| VP8 | exact | exact | exact | 300 of 300 shown | 300 of 300 | 180 of 180 decoded, same as software (62 dB) |
| AV1 | exact | exact | exact | 300 of 300 shown | 300 of 300 | 180 of 180 decoded, same as software (64 dB) |
| MPEG-2 | 71.0 dB | 71.0 dB | — | — | — | — |
| MPEG-4 | 58.0 dB | 58.0 dB | — | — | — | — |
| H.263 | 68.3 dB | 68.3 dB | — | — | — | — |
| JPEG | 75.3 dB | 75.3 dB | — | — | — | — |

¹ Chromium itself has no software HEVC decoder: its FFmpeg is built with H.264 as the only video decoder, and it plays HEVC only through a hardware decoder (`GetAllowedVideoDecoders()` in `media/ffmpeg/ffmpeg_common.cc`). It never shipped one; Google gives no reason. The patch `hevc-software` adds it, for own builds; the comparison was made with it. Without it, lossless HEVC on the VPU against the same pixels as lossless VP9 in software gives the same picture too: 62 dB at 1080p and 4K.

MPEG-2, MPEG-4, H.263 and JPEG allow small rounding differences between decoders. In Showtime and Firefox, the number of pictures and the decoder were checked, not the pictures themselves. In Chromium all pictures were counted and the last picture on the screen was compared with Chromium's own software decoder, using clips that carry colour tags ([why](vpu-testing.md#colours-which-matrix-a-player-uses)); more in [Chromium](#chromium).

## Decoding, 4K and 8K

Through ffmpeg, every picture exact. Pictures per second, VPU / CPU with all 12 cores:

| Codec | 3840x2160 | 7680x4320 |
|---|---|---|
| H.264 | 160 / 311 | 46 / 83 |
| HEVC | 210 / 203 | 57 / 49 |
| VP9 | 200 / 120 | 52 / 57 |
| AV1 | 214 / 98 | 67 / 34 |
| VP8 | 166 / 77 | not possible; 4096x4096: 61 / 47 |

The test picture is easy to compress, so the CPU is slower with real films. The VPU leaves the CPU free: for 30 seconds of 1080p HEVC it used 0.09 s of CPU time, the software decoder 11.4 s.

**10-bit** H.264, HEVC, VP9 and AV1 are exact up to 8K through ffmpeg, and play in Firefox, VLC and Showtime.

## A film at 60 pictures per second

30 seconds of Big Buck Bunny (© Blender Foundation, CC BY 3.0), 1802 pictures, in 4K and scaled to 2560x1440, on a virtual 2560x1440 screen, all with the VPU. Pictures lost:

| Codec | Showtime | VLC | Firefox | Chromium |
|---|---|---|---|---|
| H.264, 4K (see below) | 0 | 1 | 42 | 1 |
| HEVC, 4K | 0 | 0 | 37 | 1 |
| HEVC 10-bit, 4K | 0 | 224 | 49 | 1 |
| VP9, 4K | 0 | 0 | 62 | 2 |
| AV1, 4K | 0 | 0 | 64 | 1 |
| all five, 2560x1440 | 0 | 0 | 51–70 | 0–2 |

**H.264 in 4K:** this file was cut from the film without re-encoding. It starts at the keyframe 1.1 s earlier, and the file marks those first 66 pictures as hidden. ffmpeg and Firefox decode them and don't show them. VLC and Chromium on the VPU show them too late and count them as lost: 27 and 69, all at the start. Chromium in software hides them. The row shows the same film cut cleanly at a keyframe (1518 pictures), so it measures playback, not the file. The other films start with a keyframe.

**CPU** while the film plays, in percent of one of the 12 cores: all processes of the player, from 5 s after its start to the end. The compositor (mutter, Xwayland) comes on top: 4–6%, for VLC 8–10% (17% with 10-bit HEVC in 4K).

| Player | VPU, 2560x1440 | VPU, 4K | software, 4K | software, 2560x1440 |
|---|---|---|---|---|
| Showtime | 22–26% | 25–30% | 368% (VP9); H.264, HEVC: 593–802% and only 2–56 pictures shown; AV1: no decoder | 453%, 337 pictures too late |
| Chromium | 35–39% | 34–36% | 249–353%; HEVC 306%, HEVC 10-bit 589% | 165–255%; HEVC 10-bit 313% |
| VLC | 34–37%; HEVC 10-bit 64% | 69–72%; HEVC 10-bit 121% | 241–314%; HEVC 10-bit 518% | 166% |
| Firefox | 74–76% | 66–69% | 304–382%; HEVC 10-bit 603% | 239% |

For Showtime, VLC and Firefox, software at 2560x1440 is measured only with H.264 so far. Chromium's software HEVC comes from the patch `hevc-software`.

H.264, HEVC, VP9 and AV1 cost the same: with the VPU the codec doesn't matter for the CPU. The decoding itself costs almost nothing (ffmpeg, [above](#decoding-4k-and-8k)); the rest is the player handing the pictures to the screen.

**What it means:** at 4K the VPU saves 2 to 5 cores: Chromium, Firefox and VLC need a third to a tenth of their software CPU, and Showtime can only play 4K with it. Showtime and Chromium play 4K and 1440p smoothly with a quarter to a third of one core. VLC is fine at 1440p; at 4K it needs twice the CPU, and with 10-bit HEVC more than a core and loses pictures. The VPU isn't the cause: VLC loses about as many in software (23 with H.264, 226 with 10-bit HEVC). Firefox needs the most and loses 2–4% of the pictures in every case; without the VPU it loses more (54–343). Showtime can't play H.264, HEVC and AV1 at 4K in software at all.

## Chromium

Tested with `ungoogled-chromium` from the [pf4public overlay](https://github.com/PF4Public/gentoo-overlay), built with the V4L2 decoder and all eight patches ([how](vpu-setup.md#chromium)). Its sandbox stays on. With `v4l2-decode-default` it uses the VPU without any start option: `chrome://gpu` says "Video Decode: Hardware accelerated".

| Video | Result |
|---|---|
| H.264, VP9, AV1 | on the VPU up to 8K |
| VP8 | on the VPU up to 4K |
| VP9 and AV1, 10-bit | on the VPU up to 8K. In 10 bits with the patches `v4l2-p010` and `v4l2-single-plane-p010` (1080p, 4K, 8K); without them Chromium picks the 8-bit format the driver also offers, and the VPU rounds to 8 bits |
| H.264, 10-bit | in software |
| HEVC, 8 and 10-bit | on the VPU up to 8K, with the `v4l2-hevc` patch; lossless HEVC too. In software only with `hevc-software` ([¹](#decoding-1080p)); 10-bit on the VPU as with VP9 and AV1. Without the driver patch `poll-wakeup` about 1 in 6 starts showed no picture and no error: the driver's `poll()` missed the first pictures when Chromium started waiting before the picture buffers existed. With it, 36 of 36 starts played |
| VP9, 12-bit | 1080p switches to software; 4K shows nothing |

**Colours:** with the `v4l2-bt709` patch, video marked as BT.709 (most HD video) or BT.601 looks the same on the VPU and in software: 62–69 dB at 1080p and 4K, 49–53 dB at 480p, in H.264, VP8, VP9 and AV1. Without the patch Chromium converts BT.709 with the BT.601 matrix, a workaround for ChromeOS devices. Video without colour information: Chromium's own software decoders assume BT.601 for VP9 and AV1, its hardware path BT.709, so without a fix those two differ (25 dB), in Chromium itself, not on the VPU. 10-bit video differs in Chromium's software path, mostly in blue (about 31 dB against the VPU; against the same clip in 8 bits the VPU is 35–38 dB, software 31 dB, blue 27 dB); the VPU picture is the right one. The cause: Chromium converts software-decoded 10-bit video to RGB on the CPU with libyuv, and libyuv caps the factor by which Cb adds to blue at 128 instead of 135 for BT.709 (a limit its x86 code needs, Arm code doesn't). Measured against the clip itself, blue is Y + 1.751 Cb instead of Y + 1.856 Cb; red and green are right. The patch `libyuv-arm64-exact-blue` removes the cap on arm64, as Chromium's Android build already does; not yet tested in a build. The patch `untagged-colour-guess` makes all of Chromium guess by height, like other players (BT.709 from 720 lines up): untagged video then matches too, 74–77 dB at 1080p and 50–54 dB at 480p in all codecs.

**Dropped pictures:** 0–15 of 180 at 30 pictures per second, with the VPU and in software; 0–2 of 360 at 60.

**CPU:** all Chromium processes together, in percent of one of the 12 cores, while a clip plays:

| | 1080p | 4K |
|---|---|---|
| VPU (H.264, VP8, VP9, AV1) | 42–47% | 41–48% |
| software, H.264 | 55% | 118% |
| software, VP8 | 73% | 93% |
| software, VP9 | 80% | 199% |
| software, AV1 | 77% | 176% |

With the VPU the load doesn't grow with the size; about a third of a core is Chromium's GPU process, which hands the pictures to the screen.

## Encoding, 1080p

A generated picture at 30 pictures per second and 6 Mbit/s (VP8: 20 Mbit/s), against the source:

| Codec | VPU, ffmpeg | VPU, GStreamer | CPU encoder |
|---|---|---|---|
| H.264 | 42.5 dB | 41.8 dB | `libx264` 44.8 dB |
| HEVC | 43.0 dB | 43.5 dB | `libx265` 43.4 dB |
| VP9 | 42.4 dB | 42.5 dB | — |
| VP8 | 50.0 dB | 50.3 dB | `libvpx` 53.8 dB |
| JPEG | 48.5 dB (quality 90) | 41.0 dB (default quality) | — |

H.264, HEVC, VP9 and JPEG also encode at 4K and 8K, VP8 at 4K.

## Known problems

| Problem | State |
|---|---|
| **12-bit video:** Firefox plays VP9 in software but shows no picture for HEVC; VLC shows neither; Showtime fails with both | VLC and Firefox can play both in software, and Showtime can play VP9: they should switch to it; open |
| **Firefox** crashed in 2 of 6 runs with five videos playing at once, then in 0 of 20 | cause unknown |
| **VLC at 8K** loses 15–17 of 180 pictures | not the VPU: VLC loses 15–44 in software |
| **VLC with `--codec=gstdecode,any`** leaves out the last 5–13 pictures | open; plain `vlc` isn't affected |
| **VP8 made by the VPU** looks wrong in ffmpeg's own `vp8` decoder when it uses threads | an ffmpeg bug; `libvpx`, the VPU and `-threads 1` are right |
| **Other boards** with the CIX P1 | not tested |
