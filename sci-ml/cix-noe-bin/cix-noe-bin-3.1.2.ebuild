# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cix-npu-venv unpacker

# CIX's NOE runtime (libnoe) from the Debian package cix-noe-umd 3.1.2 (radxa-pkg/cix-prebuilt release 26Q2-2607).
# Runs compiled .cix models. Closed. It does no NPU work itself: it dlopens libaipudrv.so (Arm China's open UMD,
# sci-ml/compass-npu-umd), which no CIX package ships. The Python module (CPython 3.10-3.13) goes into the shared
# Python 3.11 venv of sci-ml/cix-npu-venv.
DESCRIPTION="CIX NOE runtime library for the Zhouyi V3 NPU (prebuilt, closed)"
HOMEPAGE="https://github.com/radxa-pkg/cix-prebuilt"
SRC_URI="https://github.com/radxa-pkg/cix-prebuilt/releases/download/26Q2-2607/cix-noe-umd_${PV}_arm64.deb"
S="${WORKDIR}"

# the package states no licence at all
LICENSE="all-rights-reserved"
SLOT="0"
KEYWORDS="-* ~arm64"
RESTRICT="bindist mirror strip"

RDEPEND="
	sci-ml/cix-npu-venv
	sci-ml/compass-npu-umd
	sys-devel/gcc:*
"
BDEPEND="
	$(unpacker_src_uri_depends)
	dev-lang/python:3.11
"

QA_PREBUILT="opt/cix-noe/* ${CIX_VENV_SITE#/}/libnoe/*"

NOE_DIR="/opt/cix-noe"
# SHA-256 of the closed files as unpacked from the .deb; the Manifest checks the .deb
FILE_SHA256=(
	"2fabb9d161491add3ab4d6cac5fd921670c007bc273d6a0f840c7e7de6d5f3f4  usr/share/cix/lib/libnoe.so.3.1.0"
	"65b549c2306a48925f4f0b4db4b46a1cf3d74f2f85ccd48262e3a2a5cef9bff4  usr/share/cix/pypi/libnoe-3.1.2-py3-none-manylinux2014_aarch64.whl"
)

src_prepare() {
	default
	printf '%s\n' "${FILE_SHA256[@]}" | sha256sum --check --strict || die "checksum mismatch"
}

src_install() {
	exeinto "${NOE_DIR}"/lib
	doexe usr/share/cix/lib/libnoe.so.3.1.0
	# the library's SONAME is plain libnoe.so
	dosym libnoe.so.3.1.0 "${NOE_DIR}"/lib/libnoe.so.3
	dosym libnoe.so.3.1.0 "${NOE_DIR}"/lib/libnoe.so

	insinto "${NOE_DIR}"/include
	doins usr/share/cix/include/npu/cix_noe_standard_api.h

	# Python module (self-contained, dlopens libaipudrv.so too) into the shared venv
	cix_venv_install_wheel usr/share/cix/pypi/libnoe-${PV}-py3-none-manylinux2014_aarch64.whl

	insinto /usr/$(get_libdir)/pkgconfig
	newins - cix-noe.pc <<-EOF
		prefix=${EPREFIX}${NOE_DIR}
		libdir=\${prefix}/lib
		includedir=\${prefix}/include

		Name: cix-noe
		Description: CIX NOE runtime for the Zhouyi NPU
		Version: ${PV}
		Libs: -L\${libdir} -Wl,-rpath,\${libdir} -lnoe
		Cflags: -I\${includedir}
	EOF
}

pkg_postinst() {
	elog "libnoe is in ${NOE_DIR}/lib (pkg-config: cix-noe). Python: cix-npu-python -c 'from libnoe import NPU'"
}
