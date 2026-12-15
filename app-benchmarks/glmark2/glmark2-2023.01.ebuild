# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit meson

DESCRIPTION="OpenGL (ES) 2.0 benchmark"
HOMEPAGE="https://github.com/glmark2/glmark2"
SRC_URI="https://github.com/glmark2/glmark2/archive/refs/tags/${PV}.tar.gz -> ${P}.tar.gz"

LICENSE="GPL-3 SGI-B-2.0"
SLOT="0"
KEYWORDS="~arm64"

# Wayland and DRM, each with desktop GL and GLES 2; the binaries are glmark2-wayland, glmark2-es2-wayland,
# glmark2-drm and glmark2-es2-drm
DEPEND="
	dev-libs/wayland
	media-libs/libglvnd
	media-libs/libjpeg-turbo:=
	media-libs/libpng:=
	media-libs/mesa
	virtual/libudev
	x11-libs/libdrm
"
RDEPEND="${DEPEND}"
BDEPEND="
	dev-libs/wayland-protocols
	dev-util/wayland-scanner
	virtual/pkgconfig
"

src_configure() {
	local emesonargs=(
		-Dflavors=wayland-gl,wayland-glesv2,drm-gl,drm-glesv2
	)
	meson_src_configure
}
