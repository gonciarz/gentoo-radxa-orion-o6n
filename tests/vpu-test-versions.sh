#!/bin/bash
# Copyright 2026 The gentoo-radxa-orion-o6n authors
# SPDX-License-Identifier: GPL-2.0-only
# vpu-test-versions: what is being tested: kernel, packages, patches and the loaded driver. Changes nothing.
# tests/vpu-test run saves this with the results.
date "+%F %T"; uname -r
qlist -Iv media-video/cix-vpu-driver sys-firmware/cix-vpu-firmware media-video/ffmpeg media-libs/gstreamer \
  media-plugins/gst-plugins-v4l2 media-video/vlc media-video/showtime www-client/firefox media-libs/mesa 2>/dev/null
# the module in memory can be older than the installed one: compare their build IDs
id() { od -An -v -tx1 | tr -d ' \n' | tail -c 40; }
m=$(modinfo -n amvx 2>/dev/null)
case $m in *.zst) c="zstd -dcq" ;; *.xz) c="xz -dc" ;; *.gz) c="gzip -dc" ;; *) c=cat ;; esac
a=$(cat /sys/module/amvx/notes/.note.gnu.build-id 2>/dev/null | id)
t=$(mktemp); trap 'rm -f "$t"' EXIT
b=$([ -n "$m" ] && $c "$m" > "$t" && objcopy -O binary --only-section=.note.gnu.build-id "$t" /dev/stdout 2>/dev/null | id)
echo "driver amvx in memory: ${a:-not loaded or no build ID}"
echo "driver amvx installed: ${b:-unknown}$([ -n "$a" ] && [ -n "$b" ] && { [ "$a" = "$b" ] && echo " (the same)" || echo " (DIFFERENT: reload the module)"; })"
R=$(portageq get_repo_path / o6n 2>/dev/null)
echo "driver patches in the overlay:"
[ -n "$R" ] && cd "$R/media-video/cix-vpu-driver/files" 2>/dev/null && md5sum -- *.patch
echo "user patches:"
cd /etc/portage/patches 2>/dev/null && {
  find -L * -path 'sys-kernel/*' -prune -o -name '*.patch' -exec md5sum {} + | sort -k2
  k=$(find -L sys-kernel -name '*.patch' -exec md5sum {} + 2>/dev/null | sort -k2)
  [ -n "$k" ] && echo "$(echo "$k" | md5sum | cut -d' ' -f1)  sys-kernel: $(echo "$k" | wc -l) patches together"
}
uptime
