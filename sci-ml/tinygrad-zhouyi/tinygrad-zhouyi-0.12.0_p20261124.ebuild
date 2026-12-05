# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )
inherit python-single-r1

# Leonardo Marques' tinygrad fork, branch zhouyi (upstream tinygrad 902edc37 + the ZHOUYI NPU backend), pinned to
# the commit tinygrad-npu-examples uses as its submodule. Version: upstream's pyproject version + commit date.
COMMIT="35d779018dc7bf4f4591c0f59ca2239593e1187d"

DESCRIPTION="tinygrad with the ZHOUYI backend for the CIX P1 (Sky1) Zhouyi V3 NPU"
HOMEPAGE="https://github.com/Reonarudo/tinygrad/tree/zhouyi https://github.com/Reonarudo/tinygrad-npu-examples"
SRC_URI="https://github.com/Reonarudo/tinygrad/archive/${COMMIT}.tar.gz -> ${P}-${COMMIT:0:7}.gh.tar.gz"
S="${WORKDIR}/tinygrad-${COMMIT}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~arm64"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"
# tests need the NPU
RESTRICT="test"

# the driver with the WBUF/SLOT ioctls; its header is turned into Python bindings at build time
DEPEND=">=sci-ml/cix-npu-driver-6.2.0_p2"
RDEPEND="
	${PYTHON_DEPS}
	${DEPEND}
	sci-ml/cix-npu-toolchain-bin
	$(python_gen_cond_dep 'dev-python/numpy[${PYTHON_USEDEP}]')
"
# libclang, for generating the bindings
BDEPEND="
	${PYTHON_DEPS}
	llvm-core/clang
"

TG_DIR="/usr/lib/tinygrad-zhouyi"

src_compile() {
	# tinygrad generates tinygrad/runtime/autogen/aipu.py from armchina_aipu.h on first use and writes it into its
	# own tree; do it here so the installed tree is complete and read-only. Rebuild this package after a driver
	# update that changes the header.
	local libclang
	libclang=$(ls "${BROOT}"/usr/lib/llvm/*/lib64/libclang.so 2>/dev/null | sort -V | tail -n 1)
	[[ -n ${libclang} ]] || die "libclang.so not found under /usr/lib/llvm"
	rm -f tinygrad/runtime/autogen/aipu.py || die
	ZHOUYI_AIPU_HEADER="${ESYSROOT}/usr/include/misc/armchina_aipu.h" LIBCLANG_PATH="${libclang}" \
		"${EPYTHON}" -c "from tinygrad.runtime.autogen import aipu; assert hasattr(aipu, 'AIPU_IOCTL_WBUF_ALLOC')" \
		|| die "generating the aipu bindings failed"
}

src_install() {
	# a source tree, as the examples expect (they import tinygrad and extra.zhouyi from the tree TG points at);
	# upstream's pyproject doesn't list the new zhouyi subpackages, so a wheel install would miss them
	insinto "${TG_DIR}"
	doins -r tinygrad
	insinto "${TG_DIR}"/extra
	doins -r extra/zhouyi
	python_optimize "${ED}${TG_DIR}"

	# importable from the system Python: a .pth pointing at the tree
	insinto "$(python_get_sitedir)"
	newins - tinygrad-zhouyi.pth <<<"${EPREFIX}${TG_DIR}"

	# TG: where the tinygrad-npu-examples scripts look for their tinygrad tree
	newenvd - 90tinygrad-zhouyi <<-EOF
		TG="${EPREFIX}${TG_DIR}"
	EOF

	dodoc README.md
	newdoc extra/zhouyi/README.md README.zhouyi.md
}

pkg_postinst() {
	elog "Test (new login shell, or . /etc/profile first):"
	elog "  DEV=ZHOUYI ${EPYTHON} -c \"from tinygrad import Tensor; print((Tensor([1.0,2.0])*2).numpy())\""
	elog "Expected: [2. 4.]"
}
