# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit linux-mod-r1

# ginkage/mali-dkms-cix: CIX's kbase (cixtech/cix_opensource__gpu_kernel, "CIX P1 2026Q2 RC4 RELEASE",
# DDK r54p1-11eac0) ported to kernel 7.x; commit "debian: version bump to +cix2", 2026-11-21.
# PV is the DDK release; it must match libmali and its firmware in media-libs/cix-gpu-umd.
COMMIT="e8cd2e73191d76713aeb87c3ac28d030f40afcf4"

DESCRIPTION="CIX P1 (Sky1) Mali-G720 kernel driver from Arm's DDK (mali_kbase), the vendor GPU stack"
HOMEPAGE="
	https://github.com/ginkage/mali-dkms-cix
	https://github.com/cixtech/cix_opensource__gpu_kernel
"
SRC_URI="https://github.com/ginkage/mali-dkms-cix/archive/${COMMIT}.tar.gz -> ${P}-${COMMIT:0:7}.gh.tar.gz"
S="${WORKDIR}/mali-dkms-cix-${COMMIT}"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="~arm64"

# what kbase selects in its Kconfig, and the SoC it is built for
CONFIG_CHECK="ARCH_CIX DMA_SHARED_BUFFER SYNC_FILE PM_DEVFREQ DEVFREQ_THERMAL DEVFREQ_GOV_SIMPLE_ONDEMAND"
MODULES_KERNEL_MIN=6.6

src_compile() {
	# the top Makefile's "all" builds the three modules (sky1 platform, CSF) against KDIR;
	# the eclass runs it once for all three
	local modlist=(
		mali_kbase=updates/cix:.:drivers/gpu/arm/midgard:all
		memory_group_manager=updates/cix:.:drivers/base/arm/memory_group_manager:all
		protected_memory_allocator=updates/cix:.:drivers/base/arm/protected_memory_allocator:all
	)
	local modargs=( KDIR="${KV_OUT_DIR}" )
	linux-mod-r1_src_compile
}

src_install() {
	linux-mod-r1_src_install
	# blacklisted, so a normal boot keeps panthor; the cix-gpu service of media-libs/cix-gpu-umd loads it
	insinto /lib/modprobe.d
	doins "${FILESDIR}"/cix-gpu-driver.conf
}

pkg_postinst() {
	linux-mod-r1_pkg_postinst
	elog "mali_kbase binds the same device as panthor (ACPI CIXH5000); only one can run per boot."
	elog "It is blacklisted; the cix-gpu service of media-libs/cix-gpu-umd loads it with sky1.gpu=vendor."
}
