# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cmake toolchain-funcs

DESCRIPTION="Peak compute, memory bandwidth and latency of GPUs and CPUs (OpenCL, Vulkan, CPU)"
HOMEPAGE="https://github.com/krrishnarraj/clpeak"
SRC_URI="https://github.com/krrishnarraj/clpeak/archive/refs/tags/${PV}.tar.gz -> ${P}.tar.gz"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~arm64"

# only the backends that exist on Linux with these GPUs: OpenCL, Vulkan, native CPU
# (no CUDA, ROCm, oneAPI, WebGPU, ONNX, LiteRT, Apple, no Flutter GUI); the OpenCL driver is chosen at run time
# by the ICD loader (libmali with media-libs/cix-gpu-umd[opencl], or Mesa's rusticl)
DEPEND="
	dev-libs/opencl-icd-loader
	media-libs/vulkan-loader
"
RDEPEND="${DEPEND}"
BDEPEND="
	dev-cpp/clhpp
	dev-util/opencl-headers
	dev-util/vulkan-headers
"

src_configure() {
	# use the configured compiler, not the clang the build would pick by itself
	tc-export CC CXX
	local mycmakeargs=(
		-DCLPEAK_VERSION_OVERRIDE="${PV}"
		-DCLPEAK_ENABLE_OPENCL=ON
		-DCLPEAK_ENABLE_VULKAN=ON
		-DCLPEAK_ENABLE_CPU=ON
		-DCLPEAK_ENABLE_WEBGPU=OFF
		-DCLPEAK_ENABLE_CUDA=OFF
		-DCLPEAK_ENABLE_ROCM=OFF
		-DCLPEAK_ENABLE_METAL=OFF
		-DCLPEAK_ENABLE_ONEAPI=OFF
		-DCLPEAK_ENABLE_ONNX=OFF
		-DCLPEAK_ENABLE_COREML=OFF
		-DCLPEAK_ENABLE_LITERT=OFF
		-DCLPEAK_ENABLE_GUI=OFF
	)
	cmake_src_configure
}
