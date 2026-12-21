# USB-C PD chip: does it answer on I2C5?

The O6N's USB-C socket has a ChipSea CS32G051 PD controller. CIX's kernel driver `rts5453h` and the firmware's `PdDxe` both read its port state at address `0x51` on I2C5. Under Linux the driver fails at boot (`i2c transfer error = -6`), and the socket stays without a USB role ([hardware.md](../../docs/hardware.md), workaround in [system.md](../../docs/system.md#3-system-files)).

`pdprobe.efi` asks the same question inside the firmware, before Linux starts.

## What it does

It only reads, apart from the register-select byte of the usual write-then-read:

1. lists the firmware's I2C buses;
2. asks `PdDxe` (CIX's PD driver in the firmware) which port state it holds;
3. reads the 6-byte data status (register `0x5F`) from `0x51` on I2C5, three times;
4. scans I2C5 and I2C7;
5. prints the I2C5 and I2C7 controller registers.

It shows the result on the screen and saves it as `\EFI\o6n\pdprobe-N.txt` on the EFI system partition (N = 1, 2, … for each run).

## Build and run

Needs `clang` and `lld` (no gnu-efi):

```
./build.sh
sudo install -D -m 0644 pdprobe.efi /efi/EFI/o6n/pdprobe.efi
```

Use your EFI system partition's mount point instead of `/efi`. Reboot; in the GRUB menu press `c`, then:

```
search --no-floppy --file --set=root /EFI/o6n/pdprobe.efi
chainloader /EFI/o6n/pdprobe.efi
boot
```

Press a key to return to GRUB. Repeat `chainloader` and `boot` for each run, then `normal` for the boot menu. Remove it afterwards with `sudo rm -r /efi/EFI/o6n`.

## Results on this board (2026-12-21)

Radxa UEFI 1.3.2, PD firmware Boot v1.0.0, App v1.0.0 (SMBIOS type 45). Three runs: socket empty, a USB disk in the socket, the same disk turned round. Full output in [results-2026-12-21/](results-2026-12-21/).

- **The chip doesn't answer on I2C5 in the firmware either.** All nine reads of `0x51` end with `0x8000000000000010`, which is `EFI_NO_RESPONSE`. (This first version printed no name for that code; the source here prints it.) The I2C5 scan finds no device at any address.
- **I2C7 works:** `0c`, the EEPROMs `50`–`57`, and the PD chip's second interface at `72`. Its interrupt line is wired to SMBus1, so `0c`, the SMBus alert response address, is most likely the PD chip's pending alert. On that interface PD firmware v1.0.0 answers only `GET_IC_STATUS` (the version); port status commands are refused.
- **`PdDxe` holds only its fallback:** port 0 orientation NORMAL, mode 3 (DP_D), ports 1–3 likewise exactly `PcdTypecPortDefaultModes` `{3, 4, 1, 4}`, the same in all three runs. So the firmware never reads the chip; a USB-C disk boots because of that fallback, and the plug orientation it sets is always "normal".
- **The I2C5 and I2C7 controllers are set up alike** (`CR` `0x6d0f`, the same timeout and interrupt mask), so the controller isn't the difference.

What's left is the board side of I2C5 (level shifter U2, resistors R304/R305 to the chip's I2C1 pins `PA6`/`PA7` on the v1.11 schematic) or a PD firmware that doesn't serve that interface. A reset of the chip from Linux (`PD_RESET`, GPIO007) doesn't change it either: `0x72` goes silent during the reset and comes back, `0x51` never answers.

Another O6N, with Radxa UEFI 1.3.1 and CIX's driver, did read the chip on I2C5 ([cix-installer 71eed8f9](https://github.com/ncz-os/cix-installer/commit/71eed8f9), 2026-08-18: `port 0: mode=USB orient=reverse role=host`), so boards differ.
