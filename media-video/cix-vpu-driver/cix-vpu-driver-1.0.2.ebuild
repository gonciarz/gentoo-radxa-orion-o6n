# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit linux-mod-r1

# CIX release "P1 KERNEL 7.0 VERSION 1.0.2", branch cix_mainline_dev (Debian 1.0.2-1), 2026-07-10
COMMIT="51d1ec01c0952d1d3a8b6ef2fc34a0ca84fe9436"

DESCRIPTION="CIX P1 (Sky1) VPU driver: Arm China Linlon video codec over V4L2 (module amvx)"
HOMEPAGE="https://github.com/cixtech/cix_opensource__vpu_driver"
SRC_URI="https://github.com/cixtech/cix_opensource__vpu_driver/archive/${COMMIT}.tar.gz -> cix-vpu-${PV}-${COMMIT:0:7}.gh.tar.gz"
S="${WORKDIR}/cix_opensource__vpu_driver-${COMMIT}"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="~arm64"

RDEPEND="sys-firmware/cix-vpu-firmware"

# what the driver uses: V4L2 core, videobuf2-v4l2, videobuf2-dma-sg, dma-buf
CONFIG_CHECK="VIDEO_DEV VIDEOBUF2_V4L2 VIDEOBUF2_DMA_SG DMA_SHARED_BUFFER"

PATCHES=(
	# kernel 7.3: strncpy undeclared
	"${FILESDIR}"/${P}-linux-7.3-string.patch
	# FFmpeg v4l2m2m (USE=soc) found no usable frame format
	"${FILESDIR}"/${P}-try-fmt-size.patch
	# 8K 10-bit: no more buffers than fit into the 2 GB window of the VPU
	"${FILESDIR}"/${P}-buffer-limit.patch
	# 10-bit: the standard P010 instead of a private format
	"${FILESDIR}"/${P}-p010-default.patch
	# NV12, NV21, YU12 and P010 as one buffer, as V4L2 defines them (colours in Firefox)
	"${FILESDIR}"/${P}-single-buffer-formats.patch
	# dqbuf: compare vb->memory, not vb->type (from CIX's kernel 6.6 line)
	"${FILESDIR}"/${P}-dqbuf-memory.patch
	# VP8 up to 4096x4096, as the hardware can
	"${FILESDIR}"/${P}-vp8-4096.patch
	# wake a poll() that started before STREAMON (Chromium: HEVC sometimes didn't start)
	"${FILESDIR}"/${P}-poll-wakeup.patch
)

src_prepare() {
	# the two fixes CIX ships in its Debian package come first; "default" applies PATCHES
	eapply "${S}"/debian/patches/*.patch
	default
}

src_compile() {
	# name=install-dir:source-dir:build-dir:make-target; the top Makefile's "all"
	# calls kbuild with COMPASS_DRV_BTENVAR_KPATH as the kernel build dir
	local modlist=( amvx=updates/cix:.:.:all )
	local modargs=( COMPASS_DRV_BTENVAR_KPATH="${KV_OUT_DIR}" )
	linux-mod-r1_src_compile
}

src_install() {
	linux-mod-r1_src_install
	# V4L2 controls of this codec, for applications that use them
	insinto /usr/include/linux
	doins driver/linux/mvx-v4l2-controls.h
}
