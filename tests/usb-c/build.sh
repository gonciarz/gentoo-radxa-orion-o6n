#!/bin/sh
# Build pdprobe.efi (arm64 UEFI application) with clang and lld-link; no gnu-efi needed.
set -e
cd "$(dirname "$0")"
clang --target=aarch64-unknown-windows -std=c11 -O1 -Wall -Wno-pointer-sign \
  -ffreestanding -fno-stack-protector -fno-builtin -fshort-wchar -mgeneral-regs-only \
  -nostdlib -fuse-ld=lld -Wl,-subsystem:efi_application -Wl,-entry:efi_main \
  -o pdprobe.efi pdprobe.c
ls -l pdprobe.efi
