# Results

Measured in December 2026 on a Radxa Orion O6N: kernel 7.3.6, `cix-vpu-driver` 1.0.2, ffmpeg 8.1.3, GStreamer 1.26.11, VLC 3.0.24, Showtime 50.1.1, Firefox 161.0, ungoogled-chromium 158.0.8127.107, all with the patches from this repository. Showtime ran unpatched with `GSK_RENDERER=ngl` ([why](vpu-setup.md#showtime)), except the cells marked ᵖ. The method: [vpu-testing.md](vpu-testing.md).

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

In percent of one of the 12 cores: all processes of the player, from 5 s after its start to the end. Each cell: in software → **with the VPU**.

**2560x1440**

| Film | Showtime | VLC | Firefox | Chromium |
|---|---|---|---|---|
| H.264 | 450% → **23%** | 149% → **13%** | 241% → **76%** | 176% → **36%** |
| HEVC | 265%ᵖ → **23%** | 177% → **13%** | 254% → **75%** | 202% → **35%** |
| HEVC 10-bit | 297%ᵖ ✗ → **26%** | 251% → **22%** | 345% → **75%** | 313% → **37%** |
| VP9 | 278%ᵖ → **22%** | 173% → **13%** | 256% → **74%** | 255% → **39%** |
| AV1 | – → **22%** | 117% → **12%** | 215% → **75%** | 165% → **37%** |

**4K (3840x2160)**

| Film | Showtime | VLC | Firefox | Chromium |
|---|---|---|---|---|
| H.264 | 593% ✗ → **25%** | 167% → **20%** | 304% → **69%** | 249% → **35%** |
| HEVC | 754% ✗ → **26%** | 283% → **20%** | 366% → **66%** | 306% → **35%** |
| HEVC 10-bit | 802% ✗ → **30%** | 432% → **42%** | 603% → **69%** | 589% → **35%** |
| VP9 | 368% → **26%** | 247% → **20%** | 382% → **66%** | 353% → **36%** |
| AV1 | – → **26%** | 217% → **20%** | 313% → **66%** | 268% → **34%** |

✗ can't keep up: Showtime shows only 2 to 204 of the 1802 pictures. ᵖ measured with a Showtime patch that this setup doesn't use: it makes software cheaper but playback with the VPU dearer ([why](vpu-setup.md#showtime)). Without it, H.264 needs 450% instead of 240% and loses 345 pictures instead of none; expect the same for HEVC and VP9. – not measured: GStreamer, which Showtime uses, has no AV1 software decoder in this setup. ffmpeg's `avdec_*` elements leave AV1 out; `media-plugins/gst-plugins-rs` adds one ([system-desktop.md](system-desktop.md#2-video-with-the-vpu)), not measured yet. Chromium's software HEVC comes from the patch `hevc-software`. The compositor (mutter, Xwayland) comes on top: 4–10%, for VLC up to 25% in software 4K.

### Pictures lost

Of 1802. Each cell: in software / **with the VPU**.

| Film | Showtime | VLC | Firefox | Chromium |
|---|---|---|---|---|
| H.264, 2560x1440 | 345 / **0** | 0 / **0** | 90 / **51** | 1 / **2** |
| HEVC, 2560x1440 | 0ᵖ / **0** | 0 / **0** | 82 / **53** | 2 / **2** |
| HEVC 10-bit, 2560x1440 | ✗ / **0** | 0 / **0** | 123 / **70** | 1 / **2** |
| VP9, 2560x1440 | 0ᵖ / **0** | 0 / **0** | 107 / **60** | 34 / **1** |
| AV1, 2560x1440 | – / **0** | 0 / **0** | 77 / **65** | 5 / **0** |
| H.264, 4K (see below) | ✗ / **0** | 0 / **1** | 61 / **42** | 1 / **1** |
| HEVC, 4K | ✗ / **0** | 0 / **0** | 77 / **37** | 3 / **2** |
| HEVC 10-bit, 4K | ✗ / **0** | 0 / **1** | 326 / **49** | 5 / **1** |
| VP9, 4K | 12 / **0** | 15 / **0** | 110 / **62** | 8 / **2** |
| AV1, 4K | – / **0** | 20 / **0** | 138 / **64** | 8 / **1** |

**H.264 in 4K:** this file was cut from the film without re-encoding. It starts at the keyframe 1.1 s earlier, and the file marks those first 66 pictures as hidden. ffmpeg and Firefox decode them and don't show them. VLC and Chromium on the VPU show them too late and count them as lost: 28 and 69, all at the start. Chromium in software hides them. The row shows the same film cut cleanly at a keyframe (1518 pictures), so it measures playback, not the file. The other films start with a keyframe.

### What it means

- **The VPU saves 1 to 5.5 cores per film.** With it, every player needs less than one core for every film; in software they need 1.2 to 8 cores.
- **With the VPU the codec doesn't matter:** H.264, HEVC, VP9 and AV1 cost the same. The decoding itself costs almost nothing (ffmpeg, [above](#decoding-4k-and-8k)); the rest is the player handing the pictures to the screen.
- **Showtime and Chromium** play everything with the VPU at 22–39% of one core. Showtime can't play 4K in software at all (except VP9), nor 10-bit HEVC at 2560x1440, and loses a fifth of the pictures of H.264 at 2560x1440; AV1 it plays only with the VPU here.
- **VLC** needs the least with the VPU: 12–22% at 2560x1440, 20–42% at 4K, and loses at most 1 picture, at the start, with the patch `gl-no-pbo-panfrost`. At 8K it loses none with the VPU (H.264, HEVC, VP9, AV1; in software AV1 loses 24 of 180). Without it, VLC uploaded every picture through a slow path of Mesa's Mali driver: 34–121% of a core, and 224 pictures lost with 4K 10-bit HEVC.
- **Firefox** needs the most and loses 2–4% of the pictures with the VPU, more without it (61–326).

## Chromium

`ungoogled-chromium` from the [pf4public overlay](https://github.com/PF4Public/gentoo-overlay) with the V4L2 decoder and the ten patches ([how](vpu-setup.md#chromium)), sandbox on, no start options.

| Video | Result |
|---|---|
| H.264, VP9, AV1 | VPU up to 8K |
| VP8 | VPU up to 4K |
| HEVC, 8 and 10-bit | VPU up to 8K (`v4l2-hevc`), lossless too; needs the driver patch `poll-wakeup`, without it about 1 in 6 starts stayed black. Software only with `hevc-software` ([¹](#decoding-1080p)) |
| VP9, AV1, HEVC 10-bit | VPU in 10 bits (`v4l2-p010`, `v4l2-single-plane-p010`); without them rounded to 8 bits |
| H.264 10-bit | software |
| VP9 12-bit | 1080p in software; 4K shows nothing |

**Colours:** each patch fixes one difference between the VPU and software. dB compares the same picture from both; 50 dB and more looks the same.

| Patch | Without it | With it |
|---|---|---|
| `v4l2-bt709` | BT.709 video converted with the BT.601 matrix (a ChromeOS workaround) | 62–69 dB at 1080p and 4K, 49–53 dB at 480p |
| `untagged-colour-guess` | video without colour information: software assumes BT.601, the VPU path BT.709 (25 dB) | 74–77 dB at 1080p, 50–54 dB at 480p |
| `libyuv-arm64-exact-blue` | software 10-bit has too little blue: libyuv caps the blue factor (31 dB) | 51–52 dB |
| `high-bit-depth-gpu-upload` | software 10-bit converted to RGB on the CPU, colours off on screen (35 dB) | 60–62 dB on screen, less CPU ([below](#software-10-bit-with-and-without-high-bit-depth-gpu-upload)) |

**CPU:** all Chromium processes, in percent of one core:

| | 1080p | 4K |
|---|---|---|
| VPU (H.264, VP8, VP9, AV1) | 42–47% | 41–48% |
| software, H.264 | 55% | 118% |
| software, VP8 | 73% | 93% |
| software, VP9 | 80% | 199% |
| software, AV1 | 77% | 176% |

Measured with 6-second clips, so the start is included; in 30-second 4K clips the VPU needs 24–25%. With the VPU the load doesn't grow with the size; about a third of a core is the GPU process.

**Dropped pictures:** in the headless test (virtual 60 Hz screen), 4K, 30 s:

| | VPU | software |
|---|---|---|
| H.264, 30 fps (900 pictures) | 52 | 28 |
| HEVC 10-bit, 30 fps (900) | 52 | 31 |
| H.264, 60 fps (1800) | 1 | 3 |
| HEVC 10-bit, 60 fps (1800) | 3 | 22, at 367% CPU |

At 30 fps the losses come in a steady beat against the virtual screen and vanish at 60 fps: an effect of the test, not of decoding. The only real limit is 4K60 HEVC 10-bit in software. Not yet counted on a real screen at 30 fps.

### Software 10-bit, with and without `high-bit-depth-gpu-upload`

Software 10-bit is used when the VPU can't take the video, and on machines without a hardware decoder. 4K, 30 fps, software; screen compared with the VPU:

| 4K, software | screen, without | **with** | CPU, without | **with** |
|---|---|---|---|---|
| HEVC 10-bit | 35.2 dB | **61.1 dB** | 244% | **208%** |
| VP9 10-bit | 34.9 dB | **62.4 dB** | 287% | **268%** |
| AV1 10-bit | 34.6 dB | **59.7 dB** | 239% | **218%** |
| H.264 8-bit | 62 dB | 62.2 dB | 117% | 114% |
| VP9 8-bit | 62 dB | 62.1 dB | 207% | 204% |

An unpatched Chromium gets the same with `--disable-gpu-memory-buffer-video-frames`.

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
| **GTK 4 with Vulkan** can't use OpenGL textures from Mesa's Mali driver: the driver refuses to export them (`drmPrimeHandleToFD() failed` for every picture), and GTK copies each picture instead (78% of a core instead of 23% for Showtime with the VPU) | avoided for Showtime with the patch `gl-renderer` ([Showtime](vpu-setup.md#showtime)); other GTK 4 programs that pass OpenGL textures to GTK: start them with `GSK_RENDERER=ngl`; the cause, in Mesa, is open |
| **VLC with `--codec=gstdecode,any`** leaves out the last 5–13 pictures | open; plain `vlc` isn't affected |
| **VP8 made by the VPU** looks wrong in ffmpeg's own `vp8` decoder when it uses threads | an ffmpeg bug; `libvpx`, the VPU and `-threads 1` are right |
| **Other boards** with the CIX P1 | not tested |
