# Starting point: stage3 and chroot

From an empty disk to a Gentoo chroot on the Orion O6N. It is §1 of [system.md](system.md).

Boot a recent arm64 Linux from a USB stick, for example Armbian, and create your partitions ([disk layout](#disk-layout)). Then unpack the stage3 `desktop-openrc` for arm64 and open the chroot ([below](#open-the-chroot)). Everything from [system.md §2](system.md#2-portage-configuration) on runs in the chroot as root, and later in the running system. The serial console (115200 8n1) helps when the screen stays black.

### Disk layout

This system has an unencrypted EFI partition (ESP) and LVM with XFS; `/home` and swap are encrypted. With another layout, change:

| Where | What depends on it |
|---|---|
| `kernel/dracut-o6n.conf` ([kernel](system-kernel.md#3-own-options-initramfs-settings-and-the-hook-for-the-esp-then-build)) | the `lvm` module, the drivers `dm_mod` and `xfs` |
| Packages ([§2](system.md#2-portage-configuration), [§4](system.md#4-base-packages)) | `lvm2` with `USE=lvm`, `cryptsetup`, `xfsprogs` |
| OpenRC services, runlevel `boot` | `lvm`, `dmcrypt` |
| Boot menu ([§9](system-boot.md)) | `root=`, `rootfstype=`, `rd.lvm.lv=`, and the ESP's label `NVME_EFI` |

- **Keep the ESP on `/efi`:** the kernel hook and the GRUB commands expect it there.
- **LUKS inside LVM with OpenRC:** add `rc_need="lvm"` to `/etc/conf.d/dmcrypt`. Otherwise `dmcrypt` can start before the volumes exist, and then it skips them.

### Open the chroot

On the USB system (Armbian or another Debian-based system). `tmux` keeps the shell running if SSH drops:

```bash
sudo apt install tmux curl gnupg xz-utils    # most are already there
tmux new -s gentoo                            # back later: tmux attach -t gentoo
sudo -i                                       # root shell for everything below
```

**1. Mount the new root.** Change the two device names to yours:

```bash
ROOT=/dev/nvme0n1p2                  # the formatted root file system
ESP=/dev/nvme0n1p1                   # the EFI partition (FAT32)
mkdir -p /mnt/gentoo
mount -o noatime $ROOT /mnt/gentoo
ls -A /mnt/gentoo                    # must print nothing
mkdir -p /mnt/gentoo/efi
mount -o umask=0077 $ESP /mnt/gentoo/efi
```

Mount your other volumes now too, for example a separate `/var/cache`: the stage3 has files there.

**2. Download and check the stage3:**

```bash
cd /mnt/gentoo
BASE=https://distfiles.gentoo.org/releases/arm64/autobuilds
STAGE3=$(curl -fsS $BASE/latest-stage3-arm64-desktop-openrc.txt | grep -oE '^[^ #]+\.tar\.xz')
echo $STAGE3                         # e.g. 20261122T234603Z/stage3-arm64-desktop-openrc-20261122T234603Z.tar.xz
curl -fLO $BASE/$STAGE3
curl -fLO $BASE/$STAGE3.asc

# Gentoo's release key over WKD, in a keyring of its own
install -d -m 700 /root/.gnupg-gentoo
gpg --homedir /root/.gnupg-gentoo --auto-key-locate=clear,nodefault,wkd --locate-key releng@gentoo.org
gpg --homedir /root/.gnupg-gentoo --verify ${STAGE3##*/}.asc ${STAGE3##*/}
```

It must say `Good signature from "Gentoo Linux Release Engineering (Automated Weekly Release Key)"`. The warning `This key is not certified with a trusted signature` after it is normal. On `BAD signature`, delete both files and stop.

**3. Unpack:**

```bash
tar xpf ${STAGE3##*/} --xattrs-include='*.*' --numeric-owner -C /mnt/gentoo
rm ${STAGE3##*/} ${STAGE3##*/}.asc
cat /mnt/gentoo/etc/gentoo-release
```

`--numeric-owner` keeps Gentoo's user IDs instead of the USB system's, and `--xattrs-include` keeps file capabilities.

**4. Mount the system folders, the build tmpfs, and copy DNS:**

```bash
mount --types proc /proc /mnt/gentoo/proc
mount --rbind /sys /mnt/gentoo/sys && mount --make-rslave /mnt/gentoo/sys
mount --rbind /dev /mnt/gentoo/dev && mount --make-rslave /mnt/gentoo/dev
mount --bind /run /mnt/gentoo/run && mount --make-slave /mnt/gentoo/run
install -d -o 250 -g 250 -m 775 /mnt/gentoo/var/tmp/portage    # 250 = user portage in Gentoo
mount -t tmpfs -o size=16G,uid=250,gid=250,mode=775,noatime tmpfs /mnt/gentoo/var/tmp/portage
cp --dereference /etc/resolv.conf /mnt/gentoo/etc/
findmnt -R -o TARGET,SOURCE,FSTYPE,SIZE /mnt/gentoo
```

The tmpfs is the one `make.conf` ([system.md §2](system.md#makeconf)) expects; take the size of the fstab line in [system.md §3](system.md#3-system-files).

**5. Start the chroot:**

```bash
chroot /mnt/gentoo /bin/bash
source /etc/profile
export PS1="(chroot) ${PS1}"
```

Go on with [system.md §2](system.md#2-portage-configuration). The chroot doesn't read `/etc/fstab`: after a restart of the USB system, run `sudo -i`, the `ROOT`/`ESP` lines and the mounts of step 1 (not the `ls` check), then steps 4 and 5.

**Leave the chroot:**

```bash
exit                                 # back on the USB system
umount -R /mnt/gentoo                # if it's busy: umount -R -l /mnt/gentoo
```
