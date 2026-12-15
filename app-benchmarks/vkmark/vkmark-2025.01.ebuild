# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit meson

DESCRIPTION="Vulkan benchmark"
HOMEPAGE="https://github.com/vkmark/vkmark"
SRC_URI="https://github.com/vkmark/vkmark/archive/refs/tags/${PV}.tar.gz -> ${P}.tar.gz"

LICENSE="LGPL-2.1+"
SLOT="0"
KEYWORDS="~arm64"

# window systems: Wayland and KMS (direct to the display, without a desktop); no X11
DEPEND="
	dev-libs/wayland
	media-libs/assimp:=
	media-libs/mesa
	media-libs/vulkan-loader
	x11-libs/libdrm
"
RDEPEND="${DEPEND}"
BDEPEND="
	dev-libs/wayland-protocols
	dev-util/vulkan-headers
	dev-util/wayland-scanner
	media-libs/glm
	virtual/pkgconfig
"

src_configure() {
	local emesonargs=(
		-Dxcb=false
		-Dwayland=true
		-Dkms=true
	)
	meson_src_configure
}
