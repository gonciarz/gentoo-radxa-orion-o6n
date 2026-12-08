# Gentoo on the Radxa Orion O6N

What you need to run Gentoo on the Radxa Orion O6N with the CIX P1 chip: kernel settings, a complete recipe for the system, and an overlay with drivers for the video unit (VPU) and the AI accelerator (NPU).

**Unofficial:** a user's project, not connected to Gentoo, Radxa, CIX or Arm China.

## Where to start

| You want | Read |
|---|---|
| to know what works on this board | [docs/hardware.md](docs/hardware.md) |
| to install the whole system: start here, it links the other pages in order | [docs/system.md](docs/system.md) |
| 1. from an empty disk to the chroot: partitions, stage3 | [docs/system-stage3.md](docs/system-stage3.md) |
| 2. the kernel: build, boot parameters, updates | [docs/system-kernel.md](docs/system-kernel.md) |
| 3. the NPU (experimental) | [docs/system-npu.md](docs/system-npu.md) |
| 4. the boot menu (optional, GRUB) | [docs/system-boot.md](docs/system-boot.md) |
| 5. desktop and programs, with the players' VPU patches | [docs/system-desktop.md](docs/system-desktop.md) |
| only hardware video on a Gentoo you already have | the [quick start](#quick-start-hardware-video) below, then [docs/vpu-setup.md](docs/vpu-setup.md) |
| to test a video unit, also on other hardware | [docs/vpu-testing.md](docs/vpu-testing.md) |

## Hardware video: what works

| Program | Decoding on the VPU | Encoding on the VPU |
|---|---|---|
| ffmpeg 8.1 | H.264, HEVC, VP9, VP8, AV1, MPEG-2, MPEG-4, H.263, JPEG | H.264, HEVC, VP9, VP8, JPEG |
| GStreamer 1.26 | the same | H.264, HEVC, VP9, VP8, JPEG |
| Firefox 161 | H.264, HEVC, VP9, VP8, AV1 | — |
| Chromium 158 (`ungoogled-chromium`) | H.264, HEVC, VP9, VP8, AV1 ([with ten patches](docs/vpu-results.md#chromium)) | — |
| VLC 3.0.24 | H.264, HEVC, VP9, VP8, AV1 | — |
| Showtime 50.1 | H.264, HEVC, VP9, VP8, AV1 ([with GTK's OpenGL renderer](docs/vpu-setup.md#showtime)) | — |

Up to 8K, with 8 and 10 bits per colour (4:2:0). VP8 goes up to 4096x4096. The VPU can't encode AV1 or decode 12-bit, 4:2:2 or 4:4:4 video. All numbers and known problems: [docs/vpu-results.md](docs/vpu-results.md). How they were measured, also for other hardware: [docs/vpu-testing.md](docs/vpu-testing.md).

**Tested on one board only,** an Orion O6N with kernel 7.3.6 and OpenRC. systemd should be possible, too, but isn't tested. Other CIX P1 boards, such as the Orion O6, have the same VPU and may work; reports are welcome.

## What's in here

The folder names are Gentoo's categories, as Portage needs them; the first column says what each is for.

| For | Folder | Content |
|---|---|---|
| **VPU** | `media-video/cix-vpu-driver` | CIX's kernel driver (module `amvx`) with 8 patches |
| **VPU** | `sys-firmware/cix-vpu-firmware` | the VPU's firmware, downloaded from CIX |
| **VPU** | `patches/` | patches for Gentoo's own ffmpeg, GStreamer, VLC and Firefox packages, one for Showtime from GURU, and ten for `ungoogled-chromium`, all tested. Inside, the folders are named after the packages' categories again (`media-video/` for ffmpeg, VLC and Showtime, `media-plugins/` for GStreamer, `www-client/` for the browsers) |
| **VPU** | `tests/` | the test suite `vpu-test` with its `vpu-test-*` scripts, and in `tests/tools/` the tools for single problems ([how to use them](docs/vpu-testing.md)) |
| **NPU** | `sci-ml/`, `eclass/` | **experimental:** driver and libraries for the NPU (AI accelerator); they install and load, but no real model has been run yet |
| **Kernel** | `kernel/` | one patch, options and initramfs settings for the kernel; CIX's own patches come from [cix-linux-main](https://github.com/cixtech/cix-linux-main) |
| **Docs** | `docs/` | [hardware](docs/hardware.md), [whole system](docs/system.md), [stage3 and chroot](docs/system-stage3.md), [kernel](docs/system-kernel.md), [NPU](docs/system-npu.md), [boot menu](docs/system-boot.md), [desktop](docs/system-desktop.md), [VPU setup](docs/vpu-setup.md), [VPU results](docs/vpu-results.md), [VPU testing](docs/vpu-testing.md) |

## Quick start: hardware video

1. A kernel with CIX's patches: [how to build it](docs/system-kernel.md).
2. [Add this overlay](docs/vpu-setup.md#2-overlay) with `eselect repository`.
3. [Install the driver and the firmware](docs/vpu-setup.md#3-driver-and-firmware).
4. [Copy the patches](docs/vpu-setup.md#4-patch-the-programs) for ffmpeg, GStreamer, VLC, Showtime, Firefox or Chromium and build them. Portage doesn't apply patches from an overlay by itself.
5. [Use it](docs/vpu-setup.md#5-use-it) and [test it](docs/vpu-testing.md#do-it).

## Original authors

This overlay only packages and fixes other people's work. The credit belongs first to them:

| Work | Authors |
|---|---|
| Kernel patches and config for the CIX P1 | Cix Technology Group and the authors named in each patch: [cix-linux-main](https://github.com/cixtech/cix-linux-main) |
| VPU driver `amvx` and firmware | Arm Technology (China) and Cix Technology Group: [cix_opensource__vpu_driver](https://github.com/cixtech/cix_opensource__vpu_driver); Debian packaging and its two patches by Jianfeng Liu (CIX) |
| V4L2 code in Gentoo's ffmpeg (`USE=soc`) | John Cox (Raspberry Pi) and Jonas Karlman (Kwiboo); combined for Gentoo by Chewi |
| AV1 decoder for GStreamer's V4L2 plugin (backported here) | Deepa Guthyappa Madivalara (Qualcomm), based on work by Hsia-Jun (Randy) Li (Synaptics): [commit 5a64d7b](https://github.com/GStreamer/gstreamer/commit/5a64d7b05fca24af36d6f5faf8960c208b21e6ae) |
| Colorimetry fix in GStreamer (backported here) | Ben Ashby: [commit 49bbe17](https://github.com/GStreamer/gstreamer/commit/49bbe171812b348677e2145898d40d97443e3f95) |
| VP8 up to 4096x4096 in the VPU driver | found, measured and reported with a fix by perlowja: [issue 5](https://github.com/cixtech/cix_opensource__vpu_driver/issues/5) |
| `dqbuf` memory check in the VPU driver (part of the stride patch) | Cix Technology Group, from their kernel 6.6 line (commit 523663b on `cix_p1_k6.6_master`) |
| Progressive pictures in VLC's GStreamer decoder (backported to 3.0 here) | Yann Lochet: [VLC commit 5d15332](https://code.videolan.org/videolan/vlc/-/commit/5d15332234a7d5eb58964827ec1531043edcf7c3) |
| HEVC in Chromium's stateful V4L2 decoder (ported to 158 here) | qi hou (NXP): [Chromium CL 8181726](https://chromium-review.googlesource.com/c/chromium/src/+/8181726), not merged yet |
| HEVC software decoding in Chromium (ported to 158 here) | Sta Zhu: [enable-chromium-hevc-hardware-decoding](https://github.com/StaZhu/enable-chromium-hevc-hardware-decoding) (MIT) |
| NPU driver | Arm Technology (China) and Cix Technology Group: [cix_opensource__npu_driver](https://github.com/cixtech/cix_opensource__npu_driver); fixes and additions by Reonarudo: [sky1-zhouyi-v3-driver](https://github.com/Reonarudo/sky1-zhouyi-v3-driver) |
| NPU libraries | Arm China's open [Compass_NPU_Driver](https://github.com/Arm-China/Compass_NPU_Driver); CIX's closed packages, published by Radxa: [cix-prebuilt](https://github.com/radxa-pkg/cix-prebuilt); the [tinygrad backend](https://github.com/Reonarudo/tinygrad/tree/zhouyi) by Reonarudo |
| The programs themselves | the [FFmpeg](https://ffmpeg.org), [GStreamer](https://gstreamer.freedesktop.org), [VLC](https://www.videolan.org), [Firefox](https://www.mozilla.org/firefox/), [Chromium](https://www.chromium.org), [ungoogled-chromium](https://github.com/ungoogled-software/ungoogled-chromium) and [Showtime](https://apps.gnome.org/Showtime/) projects, and the [Gentoo](https://www.gentoo.org) developers who package them |

Two of our patches are the same as fixes others sent to CIX first: EvilOlaf ([pull request 9](https://github.com/cixtech/cix_opensource__vpu_driver/pull/9)) and danste22 ([pull request 10](https://github.com/cixtech/cix_opensource__vpu_driver/pull/10)) for building the VPU driver with kernel 7.3, and danste22 ([cix-linux-main pull request 72](https://github.com/cixtech/cix-linux-main/pull/72)) for the display driver in a separate build folder (`kernel/patches/00101-…`).

Is someone missing or named wrongly? Please open an issue.

## Licences

Copyright 2026 Robert Gonciarz, for the ebuilds, scripts and documentation, unless a file says otherwise.

- **Ebuilds and scripts:** GPL-2.0-only, see [LICENSE](LICENSE).
- **Patches:** the licence of the program they change.
- **Documentation:** [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
- **Closed files:** the VPU firmware and three NPU packages (`cix-npu-toolchain-bin`, `cix-noe-bin`, `cix-npu-onnxruntime-bin`) have no stated licence. They aren't in this repository; Portage downloads them from the GitHub repositories of CIX and Radxa.

