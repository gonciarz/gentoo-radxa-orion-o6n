# Boot menu (optional)

GRUB on the Orion O6N, the last step of [system.md](system.md) (§9). The [kernel](system-kernel.md) must be installed on the ESP first.

A matter of taste: any boot loader works that starts the kernel with the [kernel parameters](system-kernel.md#kernel-command-line). This is the one used here, GRUB with a menu written by hand. `root=`, `rootfstype=`, `rd.lvm.lv=` and the label in `search` belong to this system's [disk layout](system-stage3.md#disk-layout), so put in your own.

Linux can't write UEFI boot entries here (`efi=noruntime`), so GRUB goes to the path the firmware starts by itself:

```bash
echo 'GRUB_PLATFORMS="efi-64"' >> /etc/portage/make.conf
emerge --ask sys-boot/grub
grub-install --target=arm64-efi --efi-directory=/efi --boot-directory=/efi --removable
```

`--removable` writes `EFI/BOOT/BOOTAA64.EFI`, the path the firmware boots now; `--boot-directory=/efi` puts the modules in `/efi/grub`.

Run the `grub-install` line again after each update of `sys-boot/grub`; Portage doesn't do it.

Then the menu, written by hand. Kernel updates need no change in it, because the hook keeps the file names:

```bash
cat > /efi/grub/grub.cfg <<'EOF'
# Gentoo boot menu, written by hand.
set default=gentoo
set timeout_style=menu
set timeout=3

serial
terminal_input serial console
terminal_output serial console

insmod part_gpt
insmod fat

menuentry 'Gentoo' --id gentoo {
	search --no-floppy --label --set=root NVME_EFI
	linux  /gentoo/vmlinuz root=/dev/vg0/gentoo-root rootfstype=xfs rd.lvm.lv=vg0/gentoo-root ro console=ttyAMA0,115200 console=tty0 efi=noruntime clk_ignore_unused nowatchdog watchdog_dev.handle_boot_enabled=0 rt_group_sched=0 quiet
	initrd /gentoo/initramfs.img
}
menuentry 'Gentoo (previous kernel)' --id gentoo-old {
	search --no-floppy --label --set=root NVME_EFI
	linux  /gentoo/vmlinuz.old root=/dev/vg0/gentoo-root rootfstype=xfs rd.lvm.lv=vg0/gentoo-root ro console=ttyAMA0,115200 console=tty0 efi=noruntime clk_ignore_unused nowatchdog watchdog_dev.handle_boot_enabled=0 rt_group_sched=0
	initrd /gentoo/initramfs.img.old
}
if [ "$grub_platform" = "efi" ]; then
	menuentry 'UEFI Firmware Settings' --id uefi-firmware {
		fwsetup
	}
fi
EOF
```

The menu is text only, so that it appears on the screen and on the serial console.
