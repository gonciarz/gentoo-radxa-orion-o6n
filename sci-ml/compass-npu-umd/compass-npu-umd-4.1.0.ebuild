# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit toolchain-funcs

# Arm China's Zhouyi user-mode driver (UMD) libaipudrv, release 4.1.0 (library version 6.0.0), built from source.
# Its kernel interface (armchina_aipu.h) is identical to the one in CIX's 6.2.0 driver and our
# sci-ml/cix-npu-driver 6.2.0_p2 (which only adds ioctls 30-34); 4.3.0 adds reset ioctls on 30/31, so stay on 4.1.0.
# Used directly (graphs compiled by Arm China's Compass compiler, the ELF inside a CIX .cix file) and loaded
# by CIX's closed libnoe (sci-ml/cix-noe-bin) with dlopen("libaipudrv.so").
COMMIT="f35bac0513a7757f8ba6d314d93063214da89c28"
SOVER_MAJOR=6
SOVER="6.0.0"

DESCRIPTION="Arm China Zhouyi NPU user-mode driver library (libaipudrv), Zhouyi V3 build"
HOMEPAGE="https://github.com/Arm-China/Compass_NPU_Driver"
SRC_URI="https://github.com/Arm-China/Compass_NPU_Driver/archive/${COMMIT}.tar.gz -> ${P}-${COMMIT:0:7}.gh.tar.gz"
S="${WORKDIR}/Compass_NPU_Driver-${COMMIT}/Linux/driver/umd"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~arm64"
# tests need the NPU and Arm China's test graphs
RESTRICT="test"

RDEPEND=">=sci-ml/cix-npu-driver-6.2.0_p2"

src_prepare() {
	default
	# -Werror: gcc 15/16 add -Woverloaded-virtual warnings; take the user's flags first, the Makefile's -O2 after
	sed -i \
		-e 's/^CXXFLAGS := /CXXFLAGS := $(EXTRA_CXXFLAGS) /' \
		-e 's/ -Werror / /' \
		-e 's/^LDFLAGS = -shared/LDFLAGS = $(EXTRA_LDFLAGS) -shared/' \
		Makefile || die
	grep -q 'EXTRA_CXXFLAGS' Makefile || die "Makefile layout changed"
}

src_compile() {
	mkdir -p "${T}"/out || die
	# the Makefile creates the object folders in "build-repo", a prerequisite of standard_api that parallel make
	# runs alongside the compiles; create them first
	umd_make build-repo
	umd_make standard_api
}

umd_make() {
	emake "$@" \
		CXX="$(tc-getCXX)" \
		AR="$(tc-getAR)" \
		EXTRA_CXXFLAGS="${CXXFLAGS}" \
		EXTRA_LDFLAGS="${LDFLAGS}" \
		BUILD_AIPU_VERSION=aipu_v3 \
		BUILD_TARGET_PLATFORM=hw \
		COMPASS_DRV_BTENVAR_UMD_BUILD_DIR="${T}"/obj \
		BUILD_AIPU_DRV_ODIR="${T}"/out \
		COMPASS_DRV_BTENVAR_UMD_SO_NAME="libaipudrv.so.${SOVER_MAJOR}" \
		COMPASS_DRV_BTENVAR_UMD_SO_NAME_FULL="libaipudrv.so.${SOVER}" \
		COMPASS_DRV_BTENVAR_UMD_A_NAME_FULL="libaipudrv.a" \
		COMPASS_DRV_BTENVAR_UMD_V_MAJOR="${SOVER_MAJOR}" \
		COMPASS_DRV_BTENVAR_UMD_V_MINOR="${SOVER#*.}"
}

src_install() {
	dolib.so "${T}"/out/libaipudrv.so.${SOVER}
	dosym libaipudrv.so.${SOVER} /usr/$(get_libdir)/libaipudrv.so.${SOVER_MAJOR}
	# libnoe dlopens the unversioned name
	dosym libaipudrv.so.${SOVER} /usr/$(get_libdir)/libaipudrv.so

	insinto /usr/include/aipu
	doins include/standard_api.h
	insinto /usr/include/aipu/kmd
	doins include/kmd/armchina_aipu.h include/kmd/tcb.h

	dodoc ../../../README.md
}
