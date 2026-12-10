# Desktop and programs

GNOME on Wayland with PipeWire, sound, Bluetooth, video players and Firefox on the Orion O6N: the choice made here, after [system.md](system.md) (§10). Take what you like; follow the Gentoo wiki for GNOME and PipeWire with OpenRC.

## 1. GNOME, sound, Bluetooth

GNOME 50 on arm64: the meta-packages and a few parts are still testing. Mesa comes in its testing version too, for a newer driver for the Mali GPU:

```bash
cd /etc/portage
echo 'media-video/pipewire sound-server' > package.use/pipewire
echo 'net-libs/ngtcp2 gnutls       # required by net-fs/samba (GNOME profile)' > package.use/gnome

cat > package.accept_keywords/gnome <<'EOF'
gnome-base/gnome-light ~arm64
gnome-base/gnome-core-libs ~arm64
=gnome-base/nautilus-50.4 ~arm64
=app-accessibility/at-spi2-core-2.60.7 ~arm64
=gnome-base/librsvg-2.62.4 ~arm64
gnome-base/gnome-keyring ~arm64
EOF
cat > package.accept_keywords/mesa <<'EOF'
media-libs/mesa ~arm64
dev-util/mesa_clc ~arm64           # same version as mesa
dev-util/sysprof-capture ~arm64    # needed by mesa 26.3
EOF
echo '>=llvm-runtimes/libclc-23   # mesa_clc 26.2 needs libclc 22 (LLVM 22)' > package.mask/llvm

emerge --ask --verbose '>=gnome-base/gnome-light-50' gnome-base/gdm gui-apps/gnome-console gui-libs/display-manager-init \
  sys-auth/rtkit net-wireless/bluez x11-apps/mesa-progs
```

Is the GPU used? In a terminal in GNOME, `eglinfo -B` must name the Mali-G720; `llvmpipe` would mean drawing on the CPU.

## 2. Video with the VPU

The VPU driver is part of the system ([system.md §6](system.md#6-vpu)); the players need patches to use it. Build them with the patches from the start: first the [ffmpeg](vpu-setup.md#ffmpeg) and [GStreamer](vpu-setup.md#gstreamer) steps of vpu-setup.md (after its `mkdir` lines in [step 4](vpu-setup.md#4-patch-the-programs)) and the `cp` line of its [Showtime](vpu-setup.md#showtime) step, then:

```bash
cd /etc/portage
cat > env/libaom.conf <<'EOF'
# libaom on arm64 with SVE2 in CFLAGS fails to build (Gentoo bug 987392, https://bugs.gentoo.org/987392)
MYCMAKEARGS="-DENABLE_NEON=ON -DENABLE_SVE2=OFF"
EOF
echo 'media-libs/libaom libaom.conf' > package.env/libaom

cat > package.use/video <<'EOF'
media-video/ffmpeg dav1d svt-av1 libaom x265 opus vpx
media-plugins/gst-plugins-meta ffmpeg v4l opus   # v4l: the VPU
EOF
echo 'media-video/showtime **            # from GURU, only marked ~amd64' > package.accept_keywords/showtime

# GStreamer with the VPU, and the player Showtime from the GURU overlay
emerge --ask --verbose media-plugins/gst-plugins-meta media-plugins/gst-plugins-vpx app-eselect/eselect-repository
eselect repository enable guru && emaint sync -r guru
emerge --ask --verbose media-video/showtime media-plugins/gst-plugin-gtk4
```

**AV1 in software for GStreamer (optional).** GStreamer's ffmpeg elements (`avdec_*`) leave AV1 out, so without the VPU Showtime can't play AV1 at all. `gst-plugins-rs` from GURU adds `dav1ddec`, the dav1d decoder, among other plugins. It is a large Rust build.

```bash
cd /etc/portage
cat > package.accept_keywords/gst-plugins-rs <<'EOF'
media-plugins/gst-plugins-rs **   # from GURU, only marked ~amd64; dav1d AV1 decoder for GStreamer
media-libs/vvdec **               # needed by gst-plugins-rs
EOF
emerge --ask --verbose media-plugins/gst-plugins-rs
gst-inspect-1.0 dav1ddec | grep Rank      # primary (256): below v4l2av1dec (257), so AV1 still uses the VPU
```

## 3. VLC and Firefox (optional)

Both with patches for the VPU: first the [VLC](vpu-setup.md#vlc) and [Firefox](vpu-setup.md#firefox) steps of vpu-setup.md (Firefox 161 needs the keywords there), then:

```bash
cd /etc/portage
echo 'media-video/vlc matroska libass mp3 ogg opus flac vpx dav1d x265 pulseaudio wayland' > package.use/vlc
echo '>=media-video/vlc-4.0.0_pre' > package.mask/vlc
cat > package.use/firefox <<'EOF'
www-client/firefox jpegxl -telemetry pulseaudio
media-libs/libvpx postproc        # Firefox needs it
EOF
echo 'www-client/firefox notmpfs.conf' > package.env/firefox     # too big for the tmpfs (system.md §2)

emerge --ask --verbose media-video/vlc www-client/firefox:rapid
# Firefox: the first line stops a crash at startup on arm64 (its heap checker PHC and GCC 16's unwinder);
# the second queues 30 instead of 10 pictures when Firefox decodes in software, so short slow
# moments of the decoder lose no pictures (VP9 4K: about 70 of 1802 lost before, 12 after).
# Video from the VPU uses its own queue and is not changed.
cat > /usr/lib64/firefox/defaults/pref/local-settings.js <<'EOF'
pref("memory.phc.enabled", false);
pref("media.video-queue.default-size", 30);
EOF
```
