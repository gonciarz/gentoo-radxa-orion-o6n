# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2
# @ECLASS: cix-npu-venv.eclass
# @MAINTAINER:
# o6n overlay
# @SUPPORTED_EAPIS: 8
# @BLURB: install Python wheels into the shared Python 3.11 venv /opt/cix-npu-venv
# @DESCRIPTION:
# CIX's Python wheels only exist for CPython <= 3.13 (libnoe) or exactly 3.11 (ONNX Runtime), and Gentoo no longer
# builds numpy for 3.11. sci-ml/cix-npu-venv creates a Python 3.11 venv in /opt/cix-npu-venv with the common
# dependencies (pinned PyPI wheels, checksums in the Manifest, nothing downloaded at build time); the CIX packages
# install their own wheels into it with cix_venv_install_wheel. The system Python is not touched.

case ${EAPI} in
	8) ;;
	*) die "${ECLASS}: EAPI ${EAPI:-0} not supported" ;;
esac

if [[ -z ${_CIX_NPU_VENV_ECLASS} ]]; then
_CIX_NPU_VENV_ECLASS=1

# @ECLASS_VARIABLE: CIX_VENV
# @OUTPUT_VARIABLE
# @DESCRIPTION:
# Where the venv lives.
CIX_VENV="/opt/cix-npu-venv"

# @ECLASS_VARIABLE: CIX_VENV_SITE
# @OUTPUT_VARIABLE
# @DESCRIPTION:
# The venv's site-packages.
CIX_VENV_SITE="${CIX_VENV}/lib/python3.11/site-packages"

# @ECLASS_VARIABLE: CIX_VENV_PYTHON
# @OUTPUT_VARIABLE
# @DESCRIPTION:
# The build machine's Python 3.11, used to unpack wheels and compile bytecode.
CIX_VENV_PYTHON="python3.11"

# @FUNCTION: cix_venv_install_wheel
# @USAGE: <wheel>...
# @DESCRIPTION:
# Unpacks each wheel into ${ED}${CIX_VENV_SITE}, the way pip does for these wheels: the files go in as they are,
# <name>.data/purelib and platlib are merged in, other .data parts (man pages, scripts) are dropped.
# Then compiles the bytecode with the final paths.
cix_venv_install_wheel() {
	local site="${ED}${CIX_VENV_SITE}" w d
	mkdir -p "${site}" || die
	for w; do
		einfo "Installing ${w##*/} into ${CIX_VENV}"
		"${CIX_VENV_PYTHON}" -I -m zipfile -e "${w}" "${site}" || die "unpacking ${w} failed"
	done
	for d in "${site}"/*.data; do
		[[ -d ${d} ]] || continue
		local p
		for p in purelib platlib; do
			if [[ -d ${d}/${p} ]]; then
				cp -a "${d}/${p}"/. "${site}"/ || die
			fi
		done
		rm -r "${d}" || die
	done
	# zipfile doesn't keep the execute bit; shared objects need it for QA, not for loading
	find "${site}" -name '*.so*' -type f -exec chmod 0755 {} + || die
	"${CIX_VENV_PYTHON}" -I -m compileall -q -j0 -s "${ED}" -p / "${site}" >/dev/null \
		|| die "compiling bytecode failed"
}

fi
