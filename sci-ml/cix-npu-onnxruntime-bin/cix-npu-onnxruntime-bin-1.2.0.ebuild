# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cix-npu-venv unpacker

# CIX's ONNX Runtime 1.22 with the Zhouyi execution provider, from the Debian package cix-npu-onnxruntime 1.2.0
# (radxa-pkg/cix-prebuilt 26Q2-2607, the same .deb sci-ml/cix-npu-toolchain-bin takes its three libraries from;
# downloaded once). Compiles int8 ONNX models for the NPU on the board when a session starts. Closed.
# The Python wheel is CPython 3.11 only and bundles every library it needs; it goes into the shared Python 3.11
# venv of sci-ml/cix-npu-venv, which has its dependencies.
DESCRIPTION="CIX ONNX Runtime with the Zhouyi NPU provider, for Python 3.11 (prebuilt, closed)"
HOMEPAGE="https://github.com/radxa-pkg/cix-prebuilt"
SRC_URI="https://github.com/radxa-pkg/cix-prebuilt/releases/download/26Q2-2607/cix-npu-onnxruntime_${PV}_arm64.deb"
S="${WORKDIR}"

LICENSE="all-rights-reserved"
SLOT="0"
KEYWORDS="-* ~arm64"
RESTRICT="bindist mirror strip"

RDEPEND="
	~sci-ml/cix-npu-venv-1.0
	>=sci-ml/cix-npu-driver-6.2.0_p2
"
BDEPEND="
	$(unpacker_src_uri_depends)
	dev-lang/python:3.11
"

QA_PREBUILT="${CIX_VENV_SITE#/}/onnxruntime/*"
WHEELS=(
	onnxruntime_zhouyi-1.22.0-cp311-cp311-linux_aarch64.whl
	ZhouyiOperators_x2-25.9.19-py3-none-any.whl
)
# SHA-256 as unpacked from the .deb; the Manifest checks the .deb
FILE_SHA256=(
	"55ac6563495ec0f9e37a077ded4b6a78b84178e2cb11d0983d504e412b36901b  usr/share/cix/pypi/${WHEELS[0]}"
	"dc92e6f6962aecd1423ff290bbda787c53b16c3bb4d69f679b4d89196a542f4e  usr/share/cix/pypi/${WHEELS[1]}"
)

src_prepare() {
	default
	printf '%s\n' "${FILE_SHA256[@]}" | sha256sum --check --strict || die "checksum mismatch"
}

src_install() {
	cix_venv_install_wheel "${WHEELS[@]/#/usr/share/cix/pypi/}"
}

pkg_postinst() {
	elog "Check: cix-npu-python -c \"import onnxruntime as o; print(o.get_available_providers())\""
}
