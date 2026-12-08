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

30 seconds of Big Buck Bunny (© Blender Foundation, CC BY 3.0), 1802 pictures at 60 per second, in 4K and scaled to 2560x1440, played on a virtual 2560x1440 screen. Each player plays each film twice: with the VPU and in software.

### CPU

In percent of one of the 12 cores: all processes of the player, from 5 s after its start to the end. Each cell: **with the VPU** → in software.

**2560x1440**

| Film | Showtime | VLC | Firefox | Chromium |
|---|---|---|---|---|
| H.264 | **23%** → 240% | **37%** → 170% | **76%** → 241% | **36%** → 176% |
| HEVC | **23%** → 265% | **34%** → 200% | **75%** → 254% | **35%** → 202% |
| HEVC 10-bit | **26%** → 297% ✗ | **64%** → 285% | **75%** → 345% | **37%** → 313% |
| VP9 | **22%** → 278% | **35%** → 196% | **74%** → 256% | **39%** → 255% |
| AV1 | **22%** → – | **35%** → 140% | **75%** → 215% | **37%** → 165% |

**4K (3840x2160)**

| Film | Showtime | VLC | Firefox | Chromium |
|---|---|---|---|---|
| H.264 | **25%** → 593% ✗ | **70%** → 241% | **69%** → 304% | **35%** → 249% |
| HEVC | **26%** → 754% ✗ | **72%** → 314% | **66%** → 366% | **35%** → 306% |
| HEVC 10-bit | **30%** → 802% ✗ | **121%** → 518% | **69%** → 603% | **35%** → 589% |
| VP9 | **26%** → 368% | **69%** → 281% | **66%** → 382% | **36%** → 353% |
| AV1 | **26%** → – | **70%** → 246% | **66%** → 313% | **34%** → 268% |

✗ can't keep up: Showtime shows only 2 to 204 of the 1802 pictures. – not measured: GStreamer, which Showtime uses, has no AV1 software decoder in this setup. ffmpeg's `avdec_*` elements leave AV1 out; `media-plugins/gst-plugins-rs` adds one ([system-desktop.md](system-desktop.md#2-video-with-the-vpu)), not measured yet. Chromium's software HEVC comes from the patch `hevc-software`. The compositor (mutter, Xwayland) comes on top: 4–10%, for VLC up to 28% in software 4K.

### Pictures lost

Of 1802. Each cell: **with the VPU** / in software.

| Film | Showtime | VLC | Firefox | Chromium |
|---|---|---|---|---|
| H.264, 2560x1440 | **0** / 0 | **0** / 0 | **51** / 90 | **2** / 1 |
| HEVC, 2560x1440 | **0** / 0 | **0** / 1 | **53** / 82 | **2** / 2 |
| HEVC 10-bit, 2560x1440 | **0** / ✗ | **0** / 1 | **70** / 123 | **2** / 1 |
| VP9, 2560x1440 | **0** / 0 | **0** / 1 | **60** / 107 | **1** / 34 |
| AV1, 2560x1440 | **0** / – | **0** / 1 | **65** / 77 | **0** / 5 |
| H.264, 4K (see below) | **0** / ✗ | **1** / 23 | **42** / 61 | **1** / 1 |
| HEVC, 4K | **0** / ✗ | **0** / 0 | **37** / 77 | **2** / 3 |
| HEVC 10-bit, 4K | **0** / ✗ | **224** / 238 | **49** / 326 | **1** / 5 |
| VP9, 4K | **0** / 12 | **0** / 14 | **62** / 110 | **2** / 8 |
| AV1, 4K | **0** / – | **0** / 34 | **64** / 138 | **1** / 8 |

**H.264 in 4K:** this file was cut from the film without re-encoding. It starts at the keyframe 1.1 s earlier, and the file marks those first 66 pictures as hidden. ffmpeg and Firefox decode them and don't show them. VLC and Chromium on the VPU show them too late and count them as lost: 27 and 69, all at the start. Chromium in software hides them. The row shows the same film cut cleanly at a keyframe (1518 pictures), so it measures playback, not the file. The other films start with a keyframe.

### What it means

- **The VPU saves 1 to 5.5 cores per film.** With it, every player needs less than one core for every film (only VLC with 10-bit HEVC in 4K needs 1.2); in software they need 1.4 to 8 cores.
- **With the VPU the codec doesn't matter:** H.264, HEVC, VP9 and AV1 cost the same. The decoding itself costs almost nothing (ffmpeg, [above](#decoding-4k-and-8k)); the rest is the player handing the pictures to the screen.
- **Showtime and Chromium** play everything with the VPU at 22–39% of one core. Showtime can't play 4K in software at all (except VP9), nor 10-bit HEVC at 2560x1440; AV1 it plays only with the VPU here.
- **VLC** is fine at 2560x1440. At 4K it needs twice the CPU, and with 10-bit HEVC more than a core and loses pictures. The VPU isn't the cause: VLC loses about as many in software.
- **Firefox** needs the most and loses 2–4% of the pictures with the VPU, more without it (61–326).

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

**Colours:** with the `v4l2-bt709` patch, video marked as BT.709 (most HD video) or BT.601 looks the same on the VPU and in software: 62–69 dB at 1080p and 4K, 49–53 dB at 480p, in H.264, VP8, VP9 and AV1. Without the patch Chromium converts BT.709 with the BT.601 matrix, a workaround for ChromeOS devices. Video without colour information: Chromium's own software decoders assume BT.601 for VP9 and AV1, its hardware path BT.709, so without a fix those two differ (25 dB), in Chromium itself, not on the VPU. 10-bit video in Chromium's software path had too little blue. Chromium converts software-decoded 10-bit video to RGB on the CPU with libyuv, and libyuv by default caps the factor by which Cb adds to blue at 128 instead of 135 for BT.709. Its SIMD code works with the exact factors on Arm and x86; Chromium's Android build uses them, the Linux build doesn't. Measured against the clip itself, blue was Y + 1.751 Cb instead of Y + 1.856 Cb; red and green were right. With the patch `libyuv-arm64-exact-blue` blue is Y + 1.845 Cb, as on the VPU (Y + 1.849 Cb): the software picture matches the VPU picture at 51–52 dB (before about 31 dB), and on screen blue is as close as red and green (38 dB, before 27.5 dB). The screen picture still differs because on Linux Chromium converts software 10-bit frames to RGB on the CPU (to 10-bit RGB, with libyuv) before they reach the compositor, which would let the GPU do it. With the patch `high-bit-depth-gpu-upload` the GPU converts them: the screen picture matches the VPU, and 10-bit in software needs less CPU ([table](#software-10-bit-with-and-without-high-bit-depth-gpu-upload)); the start option `--disable-gpu-memory-buffer-video-frames` does the same for an unpatched Chromium. 8-bit video is not affected. The patch `untagged-colour-guess` makes all of Chromium guess by height, like other players (BT.709 from 720 lines up): untagged video then matches too, 74–77 dB at 1080p and 50–54 dB at 480p in all codecs.

**Dropped pictures:** in the headless test, 0–15 of 180 at 30 pictures per second, with the VPU and in software; 0–2 of 360 at 60. Longer 4K clips (30 s) show where they come from:

| 4K, 30 s | VPU | software |
|---|---|---|
| H.264, 30 fps (900 pictures) | 52, two every 1.1–1.4 s | 28 |
| HEVC 10-bit, 30 fps (900) | 52, two every 0.7–1.4 s | 31 |
| H.264, 60 fps (1800) | 1, in the first 0.1 s | 3, at the start |
| HEVC 10-bit, 60 fps (1800) | 3, in the first 0.1 s | 22, scattered, at 367% CPU |

At 30 fps the losses keep a steady beat and grow with the length of the clip; at 60 fps, where every picture meets a refresh of the virtual 60 Hz screen, they are gone. So they come from the test's virtual screen, not from decoding. The one real limit is 4K60 HEVC 10-bit in software. On a real 60 Hz screen Chromium dropped 2 of 3500 pictures on YouTube; 30 fps on a real screen is not counted yet.

**CPU:** all Chromium processes together, in percent of one of the 12 cores, while a clip plays:

| | 1080p | 4K |
|---|---|---|
| VPU (H.264, VP8, VP9, AV1) | 42–47% | 41–48% |
| software, H.264 | 55% | 118% |
| software, VP8 | 73% | 93% |
| software, VP9 | 80% | 199% |
| software, AV1 | 77% | 176% |

With the VPU the load doesn't grow with the size; about a third of a core is Chromium's GPU process, which hands the pictures to the screen.

### Software 10-bit, with and without `high-bit-depth-gpu-upload`

Chromium decodes 10-bit video in software only when the VPU can't take it (12-bit, several videos at once, hardware decoding off), or on machines without a hardware decoder. With the VPU patches, HEVC, VP9 and AV1 10-bit normally play on the VPU, so on this board the patch is a safety net; for Linux in general it is the main path for AV1 and VP9 10-bit.

4K, 30 fps, 6 s, software decoding. "Screen" compares a screenshot of the last picture with the same picture from the VPU; CPU is all Chromium processes in percent of one core.

| 4K, software | screen, without | **with** | CPU, without | **with** |
|---|---|---|---|---|
| HEVC 10-bit | 35.2 dB | **61.1 dB** | 244% | **208%** |
| VP9 10-bit | 34.9 dB | **62.4 dB** | 287% | **268%** |
| AV1 10-bit | 34.6 dB | **59.7 dB** | 239% | **218%** |
| H.264 8-bit | 62 dB | 62.2 dB | 117% | 114% |
| VP9 8-bit | 62 dB | 62.1 dB | 207% | 204% |

With the patch, 30 s clips at 30 and 60 fps give the same: 60.7–62.5 dB on screen.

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
