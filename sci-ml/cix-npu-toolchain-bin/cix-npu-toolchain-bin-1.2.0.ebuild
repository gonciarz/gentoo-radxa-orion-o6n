# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit unpacker

# CIX's Debian package cix-npu-onnxruntime 1.2.0 (radxa-pkg/cix-prebuilt release 26Q2-2607, 2026-07-08).
# We take only the AIPU compiler toolchain from it: an LLVM-based clang / assembler / linker for the Zhouyi
# "aipux2" target (btaipucc, btaipuas, btaipuld), which the tinygrad ZHOUYI backend loads in-process.
DESCRIPTION="CIX/Arm China AIPU compiler toolchain libraries for the Zhouyi V3 NPU (prebuilt, closed)"
HOMEPAGE="https://github.com/radxa-pkg/cix-prebuilt"
SRC_URI="https://github.com/radxa-pkg/cix-prebuilt/releases/download/26Q2-2607/cix-npu-onnxruntime_${PV}_arm64.deb"
S="${WORKDIR}"

# the package states no licence at all
LICENSE="all-rights-reserved"
SLOT="0"
KEYWORDS="-* ~arm64"
RESTRICT="bindist mirror strip"

# the three libraries need only glibc, libstdc++, libgcc_s and libgomp
RDEPEND="sys-devel/gcc:*[openmp]"
BDEPEND="$(unpacker_src_uri_depends)"

QA_PREBUILT="opt/cix-npu-toolchain/*"

LIB_DIR="usr/share/cix/lib/onnxruntime"
# SHA-256 of the three libraries as unpacked from the .deb. The Manifest already checks the .deb;
# these pin the closed binaries themselves, so a changed library inside a re-uploaded .deb stops the build.
LIB_SHA256=(
	"d970f6fc62b304c9f483f271f005f11dfb11e36fb76274beddb4c59fdc0675d2  libaiputoolchain.so"
	"10194f36fd0c369d944e9276179f9317eaaaf014ff7af766b4de5bb59a1ef146  libaipu_buildtool.so"
	"672fafb28ca775f876f1355f8a92837198ae858e434767ff140ebb353ed38cb1  libaipu_toolchain_core.so"
)

src_prepare() {
	default
	pushd "${LIB_DIR}" >/dev/null || die
	printf '%s\n' "${LIB_SHA256[@]}" | sha256sum --check --strict || die "library checksum mismatch"
	popd >/dev/null || die
}

src_install() {
	local src=${LIB_DIR}
	exeinto /opt/cix-npu-toolchain
	doexe "${src}"/libaiputoolchain.so "${src}"/libaipu_buildtool.so "${src}"/libaipu_toolchain_core.so

	# where tinygrad's ZHOUYI backend looks for them (it reads ZHOUYI_TOOLCHAIN_DIR); not added to the
	# linker path, so nothing else on the system picks these libraries up
	newenvd - 90cix-npu-toolchain <<-EOF
		ZHOUYI_TOOLCHAIN_DIR="${EPREFIX}/opt/cix-npu-toolchain"
	EOF
}

pkg_postinst() {
	elog "Installed to /opt/cix-npu-toolchain. ZHOUYI_TOOLCHAIN_DIR is set for new login shells;"
	elog "in an open shell: . /etc/profile"
}
