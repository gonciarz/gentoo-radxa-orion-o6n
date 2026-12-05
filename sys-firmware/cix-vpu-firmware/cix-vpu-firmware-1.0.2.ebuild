# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# same CIX release as media-video/cix-vpu-driver-1.0.2
COMMIT="51d1ec01c0952d1d3a8b6ef2fc34a0ca84fe9436"

DESCRIPTION="Firmware for the CIX P1 (Sky1) VPU: one .fwb per codec (closed binaries)"
HOMEPAGE="https://github.com/cixtech/cix_opensource__vpu_driver"
SRC_URI="https://github.com/cixtech/cix_opensource__vpu_driver/archive/${COMMIT}.tar.gz -> cix-vpu-${PV}-${COMMIT:0:7}.gh.tar.gz"
S="${WORKDIR}/cix_opensource__vpu_driver-${COMMIT}"

# CIX gives no licence for the binaries; redistributed by CIX itself on GitHub
LICENSE="all-rights-reserved"
SLOT="0"
KEYWORDS="~arm64"
RESTRICT="bindist mirror strip test"

src_compile() { :; }

src_install() {
	# the driver asks for <codec><dec|enc>.fwb, e.g. av1dec.fwb, from the firmware root
	insinto /lib/firmware
	doins firmware-binaries/*.fwb
}
