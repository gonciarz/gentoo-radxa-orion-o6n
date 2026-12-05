# Kernel

The kernel for Gentoo on the Orion O6N: build, boot parameters, updates. It belongs to §4 of [system.md](system.md); everything there before §4 must be done.

Plain kernel.org Linux 7.3.6 from Gentoo's `vanilla-kernel`, with the patches and the config of CIX. It starts through ACPI; no device tree is needed.

| File in [kernel/](../kernel/) | What it does |
|---|---|
| `patches/00101-…` | lets CIX's display driver build in a separate build folder, as Gentoo does |
| `config.d/o6n.config` | compiler warnings don't stop the build; realtime priority works for PipeWire |
| `config.d/10-o6n-no-debug.config` | no debug information: a much smaller and faster build |
| `config.d/20-o6n-cix-only.config` | only the CIX platform, no other chip families |
| `config.d/30-o6n-no-other-hardware.config` | **optional:** no drivers for server storage, SD card readers, TV cards, old buses, and several network and Wi-Fi brands, such as Atheros and Broadcom |
| `config.d/31-o6n-no-graphics-cards.config` | **optional:** no drivers for PCIe graphics cards (AMD, Nvidia, Intel). Not for an Orion O6 with such a card |
| `config.d/32-o6n-not-used-here.config` | **optional:** no sensor chips, CAN, 1-Wire, GPS, touch panels and older Realtek Wi-Fi. Built and started, tests not finished |
| `dracut-o6n.conf` | drivers for the initramfs: NVMe, LVM, XFS; change it for another disk layout |
| `90-o6n-esp.install` | copies a new kernel to the ESP and keeps the previous one |

**First install the [base packages](system.md#4-base-packages) of system.md §4:** the initramfs needs `lvm2`, `dracut` and the firmware. The ESP must be mounted on `/efi`.

**Portage files for the kernel:** the version is pinned, the saved config is used, `installkernel` makes the initramfs with dracut, and the build runs on the SSD ([system.md §2](system.md#large-builds-on-the-ssd)); step 2 expects it there.

```bash
cat > /etc/portage/package.accept_keywords/kernel <<'EOF'
=sys-kernel/vanilla-kernel-7.3.6 ~arm64
=virtual/dist-kernel-7.3.6 ~arm64
EOF
cat > /etc/portage/package.use/kernel <<'EOF'
sys-kernel/vanilla-kernel savedconfig -debug
sys-kernel/installkernel dracut
EOF
echo 'sys-kernel/vanilla-kernel notmpfs.conf' > /etc/portage/package.env/kernel
```

## 1. Get CIX's patches

```bash
git clone https://github.com/cixtech/cix-linux-main.git /usr/src/cix-linux-main
git -C /usr/src/cix-linux-main checkout 3d5f8237c5a84629efb55c2c103806c00f94f161     # the tested state, 2026-11-26
```

## 2. Prepare the patches and the config

```bash
R=$(portageq get_repo_path / o6n)                   # this overlay
mkdir -p /etc/portage/patches/sys-kernel/vanilla-kernel-7.3.6 /etc/portage/savedconfig/sys-kernel
ln -sfn /usr/src/cix-linux-main/patches-7.3 /etc/portage/patches/sys-kernel/vanilla-kernel
cp $R/kernel/patches/*.patch /etc/portage/patches/sys-kernel/vanilla-kernel-7.3.6/

# CIX config, expanded on the patched source, saved once
ebuild /var/db/repos/gentoo/sys-kernel/vanilla-kernel/vanilla-kernel-7.3.6.ebuild clean prepare
cd /var/tmp/notmpfs/portage/sys-kernel/vanilla-kernel-7.3.6/work/linux-7.3
cp /usr/src/cix-linux-main/config/config-7.3.defconfig .config && make olddefconfig
cp .config /etc/portage/savedconfig/sys-kernel/vanilla-kernel
cd / && ebuild /var/db/repos/gentoo/sys-kernel/vanilla-kernel/vanilla-kernel-7.3.6.ebuild clean
```

## 3. Own options, initramfs settings and the hook for the ESP, then build

```bash
mkdir -p /etc/kernel/config.d /etc/kernel/postinst.d /etc/dracut.conf.d
cp $R/kernel/config.d/{o6n,10-o6n-no-debug,20-o6n-cix-only}.config /etc/kernel/config.d/
# optional, for a smaller kernel: read 30, 31 and 32 first, and copy only what suits your hardware, for example
# cp $R/kernel/config.d/31-o6n-no-graphics-cards.config /etc/kernel/config.d/
cp $R/kernel/dracut-o6n.conf /etc/dracut.conf.d/o6n.conf
install -m 755 $R/kernel/90-o6n-esp.install /etc/kernel/postinst.d/

mountpoint /efi && emerge --ask --verbose sys-kernel/vanilla-kernel
```

The build takes 40 minutes to an hour. Its output must show:

- `Applying user patches` with 90 patches: 89 from CIX and ours;
- dracut creating `initramfs-7.3.6.img`;
- the line `ESP: /efi/gentoo now has 7.3.6`.

```bash
grep -E '^CONFIG_(ACPI|PCI_SKY1_HOST_CIX|BLK_DEV_NVME|BLK_DEV_DM|DM_CRYPT|XFS_FS|DRM_PANTHOR|R8169|RD_ZSTD|MODULE_COMPRESS_XZ)=' /boot/config-7.3.6     # 10 lines
lsinitrd /boot/initramfs-7.3.6.img | grep -E 'nvme|dm-mod|xfs|lvm' | head
```

If it stops at the end with "Your /efi partition is not mounted", the kernel is already built: mount `/efi`, then `emerge --config '=sys-kernel/vanilla-kernel-7.3.6:7.3.6'` does only the installation.

The config is merged in this order, and later parts win: Gentoo's base, the saved CIX config, then the files in `/etc/kernel/config.d/` by name. So your own options survive a new CIX config.

## Kernel command line

Use these parameters for this board, with any boot loader. They were tested together, not one by one:

| Parameter | Why |
|---|---|
| `efi=noruntime` | UEFI runtime services off |
| `clk_ignore_unused` | clocks that no driver has claimed stay on |
| `nowatchdog watchdog_dev.handle_boot_enabled=0` | Linux leaves the watchdogs alone |
| `console=ttyAMA0,115200 console=tty0` | messages on the serial console and on the screen |

## Updating the kernel

The version is pinned in `package.accept_keywords/kernel`, so a normal system update never changes the kernel.

**Changed options, same version:**

```bash
rm -f /etc/portage/savedconfig/sys-kernel/vanilla-kernel-7.3.6     # saved by the last installation; it would win over CIX's config
mountpoint /efi && emerge --ask --oneshot =sys-kernel/vanilla-kernel-7.3.6
ln -sfn linux-7.3.6 /usr/src/linux
emerge --ask --oneshot @module-rebuild                          # VPU and NPU drivers
```

**New version,** for example 7.3.7, once Gentoo has it and CIX has patches for it:

1. Change the version and get CIX's newest patches:

   ```bash
   sed -i "s/7\.3\.6/7.3.7/" /etc/portage/package.accept_keywords/kernel
   git -C /usr/src/cix-linux-main fetch
   git -C /usr/src/cix-linux-main checkout origin/main
   ```

2. Run [step 2](#2-prepare-the-patches-and-the-config) again, with `7.3.7` instead of `7.3.6`.
3. Build and install:

   ```bash
   mountpoint /efi && emerge --ask --oneshot =sys-kernel/vanilla-kernel-7.3.7
   ln -sfn linux-7.3.7 /usr/src/linux
   emerge --ask --oneshot @module-rebuild
   ```

Reboot afterwards. The old kernel is "Gentoo (previous kernel)" in the boot menu. After a rebuild of the **same** version its modules have been replaced, so use that entry for repairs only.
