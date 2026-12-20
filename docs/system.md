# The whole system

Gentoo on the Orion O6N: the commands that differ from the [Gentoo Handbook](https://wiki.gentoo.org/wiki/Handbook:Main_Page), in the order you need them. Follow the Handbook and the Gentoo wiki for everything else, such as users, network and services.

- **Needed for this board:** this page: Portage settings, the [kernel](system-kernel.md) with its [command line](system-kernel.md#kernel-command-line), the drivers for the [VPU](vpu-setup.md) and the [NPU](system-npu.md), and the clock.
- **Personal choice:** the [disk layout](system-stage3.md#disk-layout), the [boot menu](system-boot.md), and the [desktop and programs](system-desktop.md). Take what you like.
- **Tested with OpenRC only,** in December 2026. The pages as a whole haven't been repeated on an empty disk.

Only the video unit, on a Gentoo you already have? Then [vpu-setup.md](vpu-setup.md) is enough.

## 1. Starting point

Partitions, the stage3 `desktop-openrc` and the chroot, from a USB stick: [system-stage3.md](system-stage3.md). Everything below runs in the chroot as root, and later in the running system.

## 2. Portage configuration

### make.conf

```bash
cat > /etc/portage/make.conf <<'EOF'
COMMON_FLAGS="-O2 -pipe -mcpu=cortex-a720+crypto+sha3+sm4+sve2-aes+sve2-sha3+sve2-sm4"
CFLAGS="${COMMON_FLAGS}"
CXXFLAGS="${COMMON_FLAGS}"
FCFLAGS="${COMMON_FLAGS}"
FFLAGS="${COMMON_FLAGS}"

MAKEOPTS="-j12 -l12"

# Builds run in a 16G tmpfs mounted at /var/tmp/portage.
PORTAGE_TMPDIR="/var/tmp"

# Open GPU driver: Panthor (kernel) + Mesa.
VIDEO_CARDS="panfrost"

USE="wayland pipewire screencast elogind"

LC_MESSAGES=C.utf8
EOF
```

### Large builds on the SSD

The biggest builds don't fit in the tmpfs; they go to a folder on the SSD. Here the compilers; the kernel, Firefox and Chromium add their own line on their pages:

```bash
cd /etc/portage
mkdir -p env package.env package.use package.license package.accept_keywords package.mask
install -d -o portage -g portage -m 775 /var/tmp/notmpfs

cat > env/notmpfs.conf <<'EOF'
PORTAGE_TMPDIR="/var/tmp/notmpfs"
EOF

cat > package.env/notmpfs <<'EOF'
dev-lang/rust notmpfs.conf
llvm-core/llvm notmpfs.conf
llvm-core/clang notmpfs.conf
sys-devel/gcc notmpfs.conf
EOF
```

### Profile and CPU flags

```bash
emerge-webrsync
eselect profile set default/linux/arm64/23.0/desktop/gnome     # another desktop: its own profile

emerge --ask --oneshot app-portage/cpuid2cpuflags
cpuid2cpuflags > /etc/portage/package.use/00cpu-flags
```

Then [add this overlay](vpu-setup.md#2-overlay): the kernel, the VPU and the NPU need it.

## 3. System files

Write `/etc/fstab`, and `/etc/conf.d/dmcrypt` if you encrypt something. Then:

```bash
# RAM disk for builds, expected by §2; less than 16G if the board has less than 32 GB of memory
echo 'tmpfs  /var/tmp/portage  tmpfs  size=16G,uid=portage,gid=portage,mode=775,noatime  0 0' >> /etc/fstab

# login on the serial console, at the speed of the kernel console
sed -i 's|^f0:12345:respawn:/sbin/agetty 9600 ttyAMA0 vt100|f0:12345:respawn:/sbin/agetty -L 115200 ttyAMA0 vt100|' /etc/inittab
```

The USB-C socket stays dead without this rule: its PD controller doesn't answer, so Linux never starts the socket's USB controller ([hardware.md](hardware.md)). The rule starts it as a USB host:

```bash
cp "$(portageq get_repo_path / o6n)"/udev/90-o6n-usbc-host.rules /etc/udev/rules.d/
```

In a running system, `udevadm control --reload` and `echo host > /sys/class/usb_role/CIXH2031:00-role-switch/role` make it work at once.

## 4. Base packages

The kernel's initramfs needs `lvm2`, `dracut` and the firmware, so these come before the kernel. The firmware needs its testing version, and its licence must be accepted:

```bash
echo 'sys-fs/lvm2 lvm' > /etc/portage/package.use/lvm2
echo 'sys-kernel/linux-firmware ~arm64' > /etc/portage/package.accept_keywords/linux-firmware
echo 'sys-kernel/linux-firmware linux-fw-redistributable' > /etc/portage/package.license/linux-firmware

# base system
emerge --ask --verbose sys-fs/lvm2 sys-fs/cryptsetup sys-fs/xfsprogs sys-fs/dosfstools \
  sys-kernel/linux-firmware sys-kernel/dracut app-admin/sysklogd sys-process/cronie net-misc/chrony \
  net-misc/networkmanager dev-vcs/git
```

## 5. Kernel

Linux 7.3.6 with CIX's patches, started through ACPI: [system-kernel.md](system-kernel.md).

## 6. VPU

Hardware video: install the driver and the firmware as in [vpu-setup.md, step 3](vpu-setup.md#3-driver-and-firmware).

The players need patches too (ffmpeg, GStreamer, VLC, Firefox, Chromium). They belong to the programs, so they are part of the desktop: [system-desktop.md](system-desktop.md#2-video-with-the-vpu).

## 7. NPU

The AI accelerator: [system-npu.md](system-npu.md). Experimental.

## 8. Clock

Linux can't use the board's clock (RTC), because UEFI runtime services are off (`efi=noruntime`). So OpenRC restores the time of the last shutdown, and `chrony` then sets it over the network:

```bash
rc-update del hwclock boot
rc-update add swclock boot
rc-update add chronyd default
```

Don't start `swclock` in a running system before the first shutdown: it has no saved time yet, sets the clock back to the day OpenRC was installed, and builds then fail. If it happened: `chronyc makestep`.

## 9. Boot menu (optional)

Any boot loader works that starts the kernel with the [kernel parameters](system-kernel.md#kernel-command-line). The one used here, GRUB with a menu written by hand: [system-boot.md](system-boot.md).

## 10. Desktop and programs

GNOME on Wayland, sound, Bluetooth, video players with the VPU patches, and Firefox: [system-desktop.md](system-desktop.md). It can be done in the chroot or after the first boot.
