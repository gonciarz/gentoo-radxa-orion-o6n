# What works on the Orion O6N

Checked in December 2026 on one board: kernel 7.3.6 with CIX's patches, Mesa 26.3.1, GNOME 50 on Wayland, OpenRC.

| Part | Hardware | Driver | Open source? | State |
|---|---|---|---|---|
| CPU | 8× Cortex-A720 (2.2 to 2.6 GHz), 4× Cortex-A520 (1.8 GHz) | cpufreq `schedutil` | yes | ✅ |
| GPU | Arm Mali-G720-Immortalis MC10 | kernel Panthor; Mesa Panfrost (OpenGL 3.1, OpenGL ES 3.1) and PanVK (Vulkan 1.4) | drivers yes, firmware closed (in `linux-firmware`) | ✅ GNOME, OpenGL, Vulkan; Mesa calls its Vulkan driver "not conformant" |
| HDMI | 1 socket, HDMI 2.0, up to 4K at 60 Hz, no CEC ([Radxa](https://docs.radxa.com/en/orion/o6n/hardware-use/hardware-info), [product brief](https://dl.radxa.com/orion/o6n/docs/radxa_orion_o6n_product_brief_en.pdf)) | CIX `linlondp` and `trilin-dptx`, from CIX's patches, not in mainline Linux | yes | ✅ 2560x1440; a DisplayPort-to-HDMI chip (RA620) behind the chip's display output 1, so Linux calls it `DP-2` |
| DisplayPort | 1 socket, DisplayPort 1.4 with MST, up to 4K at 120 Hz (Radxa) | the same as HDMI | yes | ✅ 2560x1440, also together with HDMI; Linux calls it `DP-3`; MST not tested |
| Video unit (VPU) | Arm China Linlon, 4 cores | CIX's `amvx`, [packaged here](vpu-setup.md) | driver GPL, firmware closed | ✅ decoding and encoding up to 8K ([results](vpu-results.md)) |
| NPU | Arm China Zhouyi V3, 3 cores | `aipu`, packaged here (`sci-ml/cix-npu-driver`) | driver GPL; parts of the libraries and the compiler closed | 🔄 small jobs run through tinygrad; no real model yet |
| Sound | 3 digital outputs, through the display sockets; the board has no headphone jack | ASoC `cix_sky1` | yes | ✅ HDMI and DisplayPort, with an ALSA profile ([setup](system-desktop.md#sound-through-hdmi-and-displayport)); Bluetooth works |
| Network | 2× Realtek RTL8125 (2.5 Gbit/s) | `r8169` | yes | ✅ one port tested at 1 Gbit/s |
| NVMe | 2 M.2 M Key slots, PCIe 4.0 x4 | `sky1-pcie`, `nvme` | yes | ✅ one slot, also starting from a drive with 4096-byte blocks (firmware 1.3.2, GRUB); ❓ the other not tested |
| Wi-Fi, Bluetooth | not on the board; tested with an Intel AX210 in the E Key slot | `iwlmvm`, `btusb` | drivers yes, firmware closed | ✅ Bluetooth headset with microphone; Wi-Fi found, connection not tested |
| USB | USB 2.0 and USB 3 | `xhci-hcd` | yes | ✅ keyboard and mouse |
| USB-C | 1 socket with video output, no charging (Radxa); PD controller ChipSea CS32G051 (Radxa's firmware drives it like a Realtek RTS5453H) | `rts5453h` for PD, `xhci-hcd` for USB | yes | ⚠️ USB works with a [udev rule](system.md#3-system-files); video doesn't. The PD controller doesn't answer on I2C5 (`i2c transfer error = -6` at boot), not even inside the firmware ([test](../tests/usb-c/README.md)), so Linux never starts the socket's USB controller; the rule starts it as a USB host. Tested: a USB 2.0 device works. With the rule the plug orientation is fixed, so 10 Gbit/s may work only one way round (not tested); no DisplayPort over USB-C, which needs the PD controller |
| Temperatures | 5 sensors | ACPI | yes | ✅ 45–55 °C while compiling on all cores; no fan control; ❓ slowing the CPU down when it gets hot: not tested |
| Clock (RTC) | only through UEFI | switched off by `efi=noruntime` | | ❌ the time is restored from the last shutdown and then set over the network ([system.md](system.md#8-clock)) |
| Suspend | the kernel offers `s2idle` and `deep` | | | ❓ not tested |
| Camera, audio DSP | | none, or not started | | ❌ not needed for normal sound |

✅ works · 🔄 in progress · ❓ not tested or unclear · ❌ doesn't work

Boot messages about missing pin groups, regulator limits and an ASoC widget come from the firmware's ACPI tables and did no harm here.

Do you have an Orion O6, or know more about one of the ❓? Reports are welcome.
