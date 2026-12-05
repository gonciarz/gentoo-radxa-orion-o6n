# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cix-npu-venv

# A Python 3.11 venv in /opt/cix-npu-venv for CIX's NPU Python packages (sci-ml/cix-noe-bin,
# sci-ml/cix-npu-onnxruntime-bin), with the dependencies they share: what onnxruntime_zhouyi 1.22.0 requires
# (numpy, protobuf, sympy + mpmath, flatbuffers, packaging, coloredlogs + humanfriendly). Gentoo no longer builds
# numpy, flatbuffers and coloredlogs for 3.11, so these are pinned PyPI wheels; the Manifest has their
# checksums and nothing is downloaded at build time. The system Python (3.14) is not touched.
# Version bump = new dependency set.
PYPI="https://files.pythonhosted.org/packages"
SRC_URI="
	${PYPI}/f2/2b/05bbeb06e2dff5eab512dfc678b1cc5ee94d8ac5956a0885c64b6b26252b/numpy-2.3.5-cp311-cp311-manylinux_2_27_aarch64.manylinux_2_28_aarch64.whl
	${PYPI}/c2/32/df4a35247923393aa6b887c3b3244a8c941c32a25681775f96e2b418f90e/protobuf-6.33.1-cp39-abi3-manylinux2014_aarch64.whl
	${PYPI}/a2/09/77d55d46fd61b4a135c444fc97158ef34a095e5681d0a6c10b75bf356191/sympy-1.14.0-py3-none-any.whl
	${PYPI}/43/e3/7d92a15f894aa0c9c4b49b8ee9ac9850d6e63b03c9c32c0367a13ae62209/mpmath-1.3.0-py3-none-any.whl
	${PYPI}/ee/1b/00a78aa2e8fbd63f9af08c9c19e6deb3d5d66b4dda677a0f61654680ee89/flatbuffers-25.9.23-py2.py3-none-any.whl
	${PYPI}/20/12/38679034af332785aac8774540895e234f4d07f7545804097de4b666afd8/packaging-25.0-py3-none-any.whl
	${PYPI}/a7/06/3d6badcf13db419e25b07041d9c7b4a2c331d3f4e7134445ec5df57714cd/coloredlogs-15.0.1-py2.py3-none-any.whl
	${PYPI}/f0/0f/310fb31e39e2d734ccaa2c0fb981ee41f7bd5056ce9bc29b2248bd569169/humanfriendly-10.0-py2.py3-none-any.whl
"
S="${WORKDIR}"

DESCRIPTION="Python 3.11 venv with the shared dependencies of CIX's NPU Python packages"
HOMEPAGE="https://pypi.org/"

# numpy (BSD; bundled OpenBLAS BSD, libgfortran GPL-3+ with the GCC runtime exception), protobuf, sympy, mpmath
# (BSD), flatbuffers (Apache-2.0), packaging (Apache-2.0 or BSD-2), coloredlogs, humanfriendly (MIT)
LICENSE="BSD Apache-2.0 || ( Apache-2.0 BSD-2 ) MIT GPL-3+ gcc-runtime-library-exception-3.1"
SLOT="0"
KEYWORDS="~arm64"
# numpy and protobuf ship prebuilt shared objects
RESTRICT="strip"

RDEPEND="dev-lang/python:3.11"
BDEPEND="dev-lang/python:3.11"

QA_PREBUILT="${CIX_VENV#/}/*"

src_unpack() {
	# wheels are unpacked straight into the image in src_install
	:
}

src_install() {
	# --without-pip: everything comes from the wheels above; the venv points at /usr/bin/python3.11
	"${CIX_VENV_PYTHON}" -m venv --without-pip "${ED}${CIX_VENV}" || die
	# the venv records where it was created: the image path, not /opt
	sed -i "s|${ED}||g" "${ED}${CIX_VENV}"/pyvenv.cfg "${ED}${CIX_VENV}"/bin/activate* || die
	! grep -rqs "${ED}" "${ED}${CIX_VENV}"/pyvenv.cfg "${ED}${CIX_VENV}"/bin || die "image path left in the venv"

	local w wheels=()
	for w in ${A}; do
		wheels+=( "${DISTDIR}/${w}" )
	done
	cix_venv_install_wheel "${wheels[@]}"

	# one command for the venv's Python
	newbin - cix-npu-python <<-EOF
		#!/bin/sh
		exec ${EPREFIX}${CIX_VENV}/bin/python "\$@"
	EOF
}

pkg_postinst() {
	elog "Python 3.11 for the CIX NPU packages: cix-npu-python (= ${CIX_VENV}/bin/python)."
	elog "The system python3 is unchanged."
}
