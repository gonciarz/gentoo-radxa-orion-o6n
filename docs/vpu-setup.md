# VPU setup

For Gentoo on arm64, as root. Tested on a Radxa Orion O6N with kernel 7.3.6.

## What the driver patches fix

The overlay's VPU driver carries eight patches. Without them:

| Patch | What goes wrong without it | Reported |
|---|---|---|
| `linux-7.3-string` | the driver doesn't build on Linux 7.3 | [pull request 10](https://github.com/cixtech/cix_opensource__vpu_driver/pull/10) |
| `try-fmt-size` | before the video size is known, the driver answers a format check with 0x0, so ffmpeg finds no usable format and doesn't use the VPU | [issue 11](https://github.com/cixtech/cix_opensource__vpu_driver/issues/11) |
| `single-buffer-formats` | `NV12`, `NV21`, `YU12` and `P010` come as two or three buffers instead of one; Firefox shows wrong colours | [issue 12](https://github.com/cixtech/cix_opensource__vpu_driver/issues/12) |
| `p010-default` | for 10-bit video the driver picks its own format `M010`, which GStreamer can't use; Showtime plays no 10-bit video | [issue 12](https://github.com/cixtech/cix_opensource__vpu_driver/issues/12) |
| `vp8-4096` | the driver offers VP8 only up to 2048x2048, although the VPU decodes 4096x4096 | [issue 5](https://github.com/cixtech/cix_opensource__vpu_driver/issues/5) |
| `buffer-limit` | 8K 10-bit fails: the driver grants more decoded pictures than fit into the VPU's memory | [issue 14](https://github.com/cixtech/cix_opensource__vpu_driver/issues/14) |
| `poll-wakeup` | Chromium sometimes doesn't start an HEVC video: a wait that begins before decoding starts is never woken | [issue 15](https://github.com/cixtech/cix_opensource__vpu_driver/issues/15) |
| `dqbuf-memory` | a check compares the wrong field when a decoded picture is handed back; CIX's own fix from their kernel 6.6 line | [issue 4](https://github.com/cixtech/cix_opensource__vpu_driver/issues/4) |

`try-fmt-size` and `p010-default` could also be solved in ffmpeg and GStreamer. Decoded lines are aligned to 16 bytes, and the GPU needs 64 when a program imports a picture as two planes, as Firefox and mpv do; on CIX's advice ([issue 13](https://github.com/cixtech/cix_opensource__vpu_driver/issues/13)) ffmpeg's `stride-align` patch asks the driver for 64, so the driver needs no patch for that.

The ffmpeg patches in step 4 change the V4L2 code from Raspberry Pi's ffmpeg, which Gentoo adds with `USE=soc`; upstream ffmpeg has older V4L2 code, which they don't fit.

## 1. Kernel

The VPU driver is a separate module, but it needs a kernel that supports the CIX P1. The tested kernel is 7.3.6 with the patches from [cix-linux-main](https://github.com/cixtech/cix-linux-main), started through ACPI; [system-kernel.md](system-kernel.md) shows how to build it.

The kernel needs these options; the ebuild checks them:

```
CONFIG_VIDEO_DEV
CONFIG_VIDEOBUF2_V4L2
CONFIG_VIDEOBUF2_DMA_SG
CONFIG_DMA_SHARED_BUFFER
```

`VIDEOBUF2_*` can't be chosen by hand; other media drivers switch them on. With ACPI, the VPU is the device `CIXH3010`:

```bash
ls /sys/bus/acpi/devices | grep CIXH3010
```

## 2. Overlay

```bash
emerge --ask app-eselect/eselect-repository dev-vcs/git
eselect repository add o6n git https://github.com/gonciarz/gentoo-radxa-orion-o6n.git
emaint sync -r o6n
```

## 3. Driver and firmware

Both are marked as testing, and the firmware has no stated licence, so you have to accept that:

```bash
mkdir -p /etc/portage/package.accept_keywords /etc/portage/package.license
cat > /etc/portage/package.accept_keywords/cix-vpu <<'EOT'
media-video/cix-vpu-driver ~arm64
sys-firmware/cix-vpu-firmware ~arm64
EOT
echo 'sys-firmware/cix-vpu-firmware all-rights-reserved' > /etc/portage/package.license/cix-vpu

emerge --ask media-video/cix-vpu-driver
modprobe amvx
ls -l /dev/video*
```

| Device | Task |
|---|---|
| `/dev/video0` | decoder |
| `/dev/video1` | encoder |
| `/dev/video2` | JPEG decoder |
| `/dev/video3` | JPEG encoder |

The numbers are different when other video devices, such as a webcam, come first. The test scripts expect the numbers above.

Rebuild the driver after every kernel update, or set `USE=dist-kernel` if you use a distribution kernel. To load a rebuilt driver, close all players and browsers, then run `rmmod amvx && modprobe amvx`.

## 4. Patch the programs

Portage reads user patches from `/etc/portage/patches`. Do ffmpeg first, because VLC and Firefox decode through it; then take the programs you use. If a patch no longer fits a newer version, the build stops with an error. Then update this overlay, or delete that patch.

```bash
mkdir -p /etc/portage/patches/{media-video,media-plugins,www-client}
mkdir -p /etc/portage/{env,package.env,package.use,package.mask,package.unmask,package.accept_keywords}
```

### ffmpeg

11 patches for version 8.1 with `USE=soc`. `stride-align` asks the VPU for picture lines aligned to 64 bytes, which Mesa's Mali driver needs when a program imports the two planes of a picture separately, as Firefox and mpv do; without it they can't show videos 426, 480, 608 or 854 wide from the VPU. The decoder option `stride_align` changes the value (0 = the driver's choice). **AV1 needs kernel headers 7.0 or newer:** with older ones ffmpeg builds without `av1_v4l2m2m` and says nothing about it.

```bash
echo 'sys-kernel/linux-headers ~arm64' > /etc/portage/package.accept_keywords/linux-headers
emerge --ask --oneshot '>=sys-kernel/linux-headers-7.0'

cp -r /var/db/repos/o6n/patches/media-video/ffmpeg /etc/portage/patches/media-video/
echo 'media-video/ffmpeg soc' > /etc/portage/package.use/ffmpeg-vpu
emerge --ask --oneshot media-video/ffmpeg
ffmpeg -hide_banner -decoders 2>/dev/null | grep v4l2m2m     # 11 decoders, av1_v4l2m2m among them
```

### GStreamer

For Showtime and other GNOME programs. 2 patches for the V4L2 plugin 1.26.11, both already accepted by GStreamer.

```bash
cp -r /var/db/repos/o6n/patches/media-plugins/gst-plugins-v4l2 /etc/portage/patches/media-plugins/
emerge --ask --oneshot media-plugins/gst-plugins-v4l2
gst-inspect-1.0 v4l2av1dec | head -3
```

### Showtime

1 patch for version 50.1.1, `gl-renderer`: Showtime draws with GTK's OpenGL renderer. GTK 4 draws with Vulkan by default, and then Showtime with the VPU needs 78% of a core for a 2560x1440 film instead of 23%, and Mesa prints `drmPrimeHandleToFD() failed` for every picture: Showtime sends the pictures through OpenGL (`glsinkbin`), and GTK's Vulkan renderer has to export them from OpenGL again, which Mesa's Mali OpenGL driver can't. Leaving `glsinkbin` out stops the errors but costs even more (115%): GTK then doesn't take the VPU's pictures without a copy. In software it is the other way round: without `glsinkbin` Showtime needs 240% instead of 450% for that film and loses no pictures instead of 345. With the VPU those films cost 23% and lose nothing, so the setup keeps `glsinkbin` and helps the VPU, not software.

The patch sets `GSK_RENDERER=ngl` in Showtime's launcher only; other GTK 4 programs keep Vulkan, and a `GSK_RENDERER` you set yourself still wins.

```bash
cp -r /var/db/repos/o6n/patches/media-video/showtime /etc/portage/patches/media-video/
emerge --ask --oneshot media-video/showtime
grep GSK_RENDERER /usr/bin/showtime
```

Without the patch: `GSK_RENDERER=ngl showtime file`.

### VLC

4 patches for version 3.0.24. `gl-no-pbo-panfrost` turns off VLC's PBO uploads on Mesa's Mali driver, where they are slow: a 4K60 HEVC 10-bit film then loses 1 instead of 221 pictures, at 43% of a core instead of 122%.

```bash
cp -r /var/db/repos/o6n/patches/media-video/vlc /etc/portage/patches/media-video/
emerge --ask media-video/vlc
```

### Firefox

1 patch, only for version 161.0, a testing version, which needs a few more testing packages. If Firefox crashes at startup, see [system-desktop.md](system-desktop.md#3-vlc-and-firefox-optional).

```bash
cp -r /var/db/repos/o6n/patches/www-client/firefox-161.0 /etc/portage/patches/www-client/
cat > /etc/portage/package.accept_keywords/firefox-vpu <<'EOT'
=www-client/firefox-161.0 ~arm64
=www-client/firefox-l10n-161.0 ~arm64
>=dev-libs/nss-3.133 ~arm64
>=dev-libs/nspr-4.41 ~arm64       # required by nss-3.134
>=media-libs/libaom-3.14.1 ~arm64 # firefox-161[system-av1]
EOT
emerge --ask =www-client/firefox-161.0
```

### Chromium

Gentoo has no Chromium package; `www-client/ungoogled-chromium` is in the [pf4public overlay](https://github.com/PF4Public/gentoo-overlay). 10 patches for version 158. Tested: `v4l2-linux-sandbox`, `v4l2-hevc`, `v4l2-bt709`, `v4l2-decode-default`, `untagged-colour-guess`, `v4l2-p010`, `v4l2-single-plane-p010`, `hevc-software` and `libyuv-arm64-exact-blue` (the right blue for software-decoded 10-bit video, [results](vpu-results.md#chromium)). `high-bit-depth-gpu-upload` lets the GPU convert software-decoded 10-bit video instead of the CPU (built and measured); without the patch, the start option `--disable-gpu-memory-buffer-video-frames` (in `CHROMIUM_FLAGS`, `/etc/chromium/default`) does the same for 10-bit video. `hevc-software` adds the software HEVC decoder that Chromium leaves out; it is for your own builds, not for Chromium itself, so leave it out if you don't want it. The build took about 13 hours on this board and needs more space than a RAM disk has, so it runs on the SSD.

```bash
eselect repository add pf4public git https://github.com/PF4Public/gentoo-overlay.git
emaint sync -r pf4public

# take only these four packages from that overlay
echo '*/*::pf4public' > /etc/portage/package.mask/pf4public

cat > /etc/portage/package.unmask/pf4public <<'EOF'
www-client/ungoogled-chromium::pf4public
www-client/chromium-common::pf4public
dev-build/gn::pf4public
dev-util/esbuild::pf4public
EOF

cat > /etc/portage/package.accept_keywords/chromium <<'EOF'
=www-client/ungoogled-chromium-158.0.8127.107_p1 ~arm64
=dev-build/gn-0.2562 ~arm64
=dev-util/esbuild-0.28.2 ~arm64
EOF

cat > /etc/portage/package.use/chromium <<'EOF'
www-client/ungoogled-chromium wayland X screencast pulseaudio proprietary-codecs -vaapi llvm_slot_23 -llvm_slot_22
dev-lang/rust-bin rustfmt rustc-dev
EOF

# the V4L2 decoder, and the build folder on the SSD
install -d -o portage -g portage -m 775 /var/tmp/notmpfs

cat > /etc/portage/env/chromium-v4l2.conf <<'EOF'
EXTRA_GN="use_v4l2_codec=true use_av1_hw_decoder=true"
PORTAGE_TMPDIR="/var/tmp/notmpfs"
EOF

echo 'www-client/ungoogled-chromium chromium-v4l2.conf' > /etc/portage/package.env/chromium

cp -r /var/db/repos/o6n/patches/www-client/ungoogled-chromium /etc/portage/patches/www-client/
# without the software HEVC decoder: rm /etc/portage/patches/www-client/ungoogled-chromium/*-hevc-software.patch
FEATURES="keepwork" emerge --ask =www-client/ungoogled-chromium-158.0.8127.107_p1
```

**If the build is interrupted,** run the same command again: with `keepwork` Portage says `WORKDIR is up-to-date, keeping...` and goes on where it stopped, even after a reboot. Without it, it starts again from zero. But `keepwork` doesn't apply patches again, and it keeps the folder after the installation: after changing a patch, delete the whole `/var/tmp/notmpfs/portage/www-client/ungoogled-chromium-*` folder and build from the start. Delete all of it, not only some files: without the setup stamp's environment the build stops with `ver_test '' -ge 1.95.0`.

## 5. Use it

**ffmpeg** uses the VPU when you name the codec:

```bash
ffmpeg -c:v hevc_v4l2m2m -i in.mkv -c:v h264_v4l2m2m -b:v 6M out.mp4
```

**Firefox, VLC and Showtime** choose the VPU by themselves. `vlc --avcodec-hw=none` switches it off.

**Chromium** with the patch `v4l2-decode-default` uses the VPU by itself; `chrome://gpu` says "Video Decode: Hardware accelerated" ([what works](vpu-results.md#chromium)). Without the patch it says "Software only", because Chromium turns the hardware decoder on by default only when VA-API is built in; then start it with an option:

```bash
ungoogled-chromium-beta --enable-features=AcceleratedVideoDecoder      # the name depends on the installed channel
```

**GStreamer encoders** ignore the bitrate unless rate control is switched on as well:

```bash
gst-launch-1.0 videotestsrc num-buffers=300 ! video/x-raw,format=NV12,width=1920,height=1080,framerate=30/1 ! \
  v4l2h264enc extra-controls=c,frame_level_rate_control_enable=1,video_bitrate=6000000 ! \
  'video/x-h264,level=(string)4.2' ! h264parse ! mp4mux ! filesink location=out.mp4
```

**Showtime prints `drmPrimeHandleToFD() failed`** for every picture, and needs about three times the CPU: it runs with GTK's Vulkan renderer. Start it with OpenGL ([Showtime](#showtime)).

To check the pictures, the speed and the players: [vpu-testing.md](vpu-testing.md#do-it).
