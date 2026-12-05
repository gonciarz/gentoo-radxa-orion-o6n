# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit linux-mod-r1 udev

# Community continuation of CIX's 6.2.0-1 driver (CIX history kept, 12 commits on top of CIX 31ee26f):
# github.com/Reonarudo/sky1-zhouyi-v3-driver, release v6.2.0-1+zv3.2 (2026-11-27). _p2 = zv3.2.
# Fixes job completion on several cores, cache maintenance, IOVA for ASIDs 1-3, probe/teardown; adds a job
# deadline, optional devfreq and the zero-copy WBUF/SLOT ioctls (30-34) that the tinygrad ZHOUYI backend needs.
# Test build against plain 7.3.6 with the config of an Orion O6N: clean.
COMMIT="f91f8dd63e4e7d646b5877e68306652a9faeb3d7"

DESCRIPTION="CIX P1 (Sky1) NPU driver, Zhouyi V3 only, with community fixes (module aipu, /dev/aipu)"
HOMEPAGE="https://github.com/Reonarudo/sky1-zhouyi-v3-driver https://github.com/cixtech/cix_opensource__npu_driver"
SRC_URI="https://github.com/Reonarudo/sky1-zhouyi-v3-driver/archive/${COMMIT}.tar.gz -> ${P}-${COMMIT:0:7}.gh.tar.gz"
S="${WORKDIR}/sky1-zhouyi-v3-driver-${COMMIT}"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="~arm64"

# devfreq is optional in this version (used when the firmware describes an SCMI perf domain)
CONFIG_CHECK="IOMMU_API IOMMU_DMA IOMMU_IOVA ARM_SCMI_PROTOCOL DMA_SHARED_BUFFER"

src_compile() {
	# the Makefile builds Zhouyi V3 + Sky1 only; no BUILD_* switches any more
	local modlist=( aipu=updates/cix:driver:driver:all )
	local modargs=(
		COMPASS_DRV_BTENVAR_KPATH="${KV_OUT_DIR}"
		COMPASS_DRV_BTENVAR_KMD_VERSION="6.2.0"
	)
	linux-mod-r1_src_compile
}

src_install() {
	linux-mod-r1_src_install
	# the driver creates /dev/aipu as 0666; limit it to the video group
	udev_dorules "${FILESDIR}"/70-cix-npu.rules
	# ioctl interface (CIX 6.2.0's + WBUF/SLOT), where tinygrad's backend looks for it
	insinto /usr/include/misc
	doins driver/armchina-npu/include/armchina_aipu.h
}

pkg_postinst() {
	linux-mod-r1_pkg_postinst
	udev_reload
	elog "Module parameters: job_deadline_s (default 30), wbuf_force_small (default 0)."
	elog "Check: modinfo -F version aipu; dmesg | grep -i aipu"
}

pkg_postrm() {
	udev_reload
}
