# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit linux-mod-r1 udev

# CIX release "P1 KERNEL 7.0 VERSION 6.2.0", branch cix_mainline_dev (Debian 6.2.0-1), 2026-07-10
COMMIT="31ee26f0b5f768d20d1fea65c2360eed7303a0a1"

DESCRIPTION="CIX P1 (Sky1) NPU driver: Arm China Zhouyi V3 (module aipu, /dev/aipu)"
HOMEPAGE="https://github.com/cixtech/cix_opensource__npu_driver"
SRC_URI="https://github.com/cixtech/cix_opensource__npu_driver/archive/${COMMIT}.tar.gz -> cix-npu-${PV}-${COMMIT:0:7}.gh.tar.gz"
S="${WORKDIR}/cix_opensource__npu_driver-${COMMIT}"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="~arm64"

# what the driver uses: devfreq with OPPs, the SMMU through the DMA API and IOVA,
# SCMI for power and clocks, dma-buf
CONFIG_CHECK="PM_DEVFREQ PM_OPP IOMMU_API IOMMU_DMA IOMMU_IOVA ARM_SCMI_PROTOCOL DMA_SHARED_BUFFER"

src_compile() {
	# the same make arguments as CIX's dkms.conf: Zhouyi V3, Sky1 platform code, devfreq on
	local modlist=( aipu=updates/cix:driver:driver:all )
	local modargs=(
		COMPASS_DRV_BTENVAR_KPATH="${KV_OUT_DIR}"
		BUILD_AIPU_VERSION_KMD=BUILD_ZHOUYI_V3
		BUILD_TARGET_PLATFORM_KMD=BUILD_PLATFORM_SKY1
		BUILD_NPU_DEVFREQ=y
		COMPASS_DRV_BTENVAR_KMD_VERSION="${PV}"
	)
	linux-mod-r1_src_compile
}

src_install() {
	linux-mod-r1_src_install
	# the driver creates /dev/aipu as 0666; limit it to the video group
	udev_dorules "${FILESDIR}"/70-cix-npu.rules
	# ioctl interface, for the user-space library
	insinto /usr/include/misc
	doins driver/armchina-npu/include/armchina_aipu.h
}

pkg_postinst() {
	linux-mod-r1_pkg_postinst
	udev_reload
}

pkg_postrm() {
	udev_reload
}
