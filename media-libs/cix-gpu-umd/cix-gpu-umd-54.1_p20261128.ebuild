# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit meson udev

# ginkage/libmali-cix: CIX's libmali r54p1 and CSF firmware (closed, from cixtech/cix_proprietary__cix_proprietary,
# "CIX P1 2026Q3 RC2.3 RELEASE", directory cix_proprietary-debs/cix-gpu-umd), with open glue that lets it live
# next to Mesa: a glvnd EGL vendor that routes each program to libmali or Mesa, a libgbm wrapper and the Vulkan WSI
# layer (prebuilt from ginkage/vulkan-wsi-layer, open). Commit of 2026-11-28 (Debian 0.54.1+cix7).
# Instead of its mali-switch (files changed by hand, then a reboot) an OpenRC service chooses the stack at every
# boot from the kernel command line (sky1.gpu=vendor, as Sky1 Linux does), so a boot menu entry switches.
COMMIT="d3681d461aee9cf70fcad357dd67f150d7c70e4a"

DESCRIPTION="Arm Mali user-space driver (libmali) for the CIX P1 (Sky1) Mali-G720, next to Mesa"
HOMEPAGE="
	https://github.com/ginkage/libmali-cix
	https://github.com/cixtech/cix_proprietary__cix_proprietary
"
SRC_URI="https://github.com/ginkage/libmali-cix/archive/${COMMIT}.tar.gz -> ${P}-${COMMIT:0:7}.gh.tar.gz"
S="${WORKDIR}/libmali-cix-${COMMIT}"

# libmali and the firmware: Arm's EULA (passing them on needs the licence text, see licenses/ARM-Mali-EULA);
# the glue and the WSI layer: MIT
LICENSE="ARM-Mali-EULA MIT"
SLOT="0"
KEYWORDS="-* ~arm64"
IUSE="opencl"
RESTRICT="bindist mirror strip"

RDEPEND="
	=x11-drivers/cix-gpu-driver-${PV%_p*}*
	dev-libs/wayland
	media-libs/libglvnd
	media-libs/vulkan-loader
	sys-apps/kmod
	sys-apps/openrc
	sys-devel/gcc:*
	x11-libs/libdrm
	x11-libs/libX11
	x11-libs/libxcb
	x11-libs/libXrandr
	opencl? ( dev-libs/opencl-icd-loader )
"

QA_PREBUILT="usr/lib*/mali/libmali.so.* usr/lib*/mali/libVkLayer_window_system_integration.so lib/firmware/mali_csffw.bin"

# SHA-256 of the closed files, the same as in CIX's release (checked 2026-12-15); the Manifest checks the tarball
FILE_SHA256=(
	"8a58bee918a2ffd0d16838dbb5c2b3dcaeb089e54810dea01910e87595ccdd89  blobs/aarch64-linux-gnu/libmali.so.0.54.1"
	"4f3043499f3a48fe2ea15cad559f26af77f5276f3348982a6a1c6f35dfe2572d  blobs/firmware/mali_csffw.bin"
	"8581a28066ebd796d2547dad24d2f8701254bfbd308851eb7e28b3cb4ce986b0  wsi/libVkLayer_window_system_integration.so"
)

src_prepare() {
	default
	printf '%s\n' "${FILE_SHA256[@]}" | sha256sum --check --strict || die "checksum mismatch"
	# the library folder for the boot service
	sed -e "s|@LIBDIR@|${EPREFIX}/usr/$(get_libdir)/mali|" "${FILESDIR}"/cix-gpu.initd > "${T}"/cix-gpu || die
}

src_install() {
	meson_src_install

	# kernel paths that also hold on a system without merged /usr
	rm -r "${ED}"/usr/lib/firmware "${ED}"/usr/lib/udev || die
	insinto /lib/firmware
	doins blobs/firmware/mali_csffw.bin
	udev_dorules data/60-mali-dma-heap.rules

	# the boot service replaces mali-switch and its modprobe files: the render node for linlondp comes from
	# linlon_dp.enable_render=1 on the vendor entry's command line, so panthor boots keep their renderD numbers
	rm -r "${ED}"/usr/sbin/mali-switch "${ED}"/usr/lib/modprobe.d || die
	doinitd "${T}"/cix-gpu

	use opencl || rm -r "${ED}"/etc/OpenCL || die

	dodoc README.md blobs/README.md wsi/README.md
}

pkg_postinst() {
	udev_reload
	elog "Installed inert: panthor and Mesa stay in use. To choose the stack at boot:"
	elog "  rc-update add cix-gpu boot"
	elog "and a boot menu entry whose kernel command line adds:"
	elog "  sky1.gpu=vendor module_blacklist=panthor linlon_dp.enable_render=1"
	elog "Which programs use libmali or Mesa: /etc/mali/app.json"
}

pkg_prerm() {
	# on removal (not on an update) undo what the boot service set up in vendor mode
	if [[ -z ${REPLACED_BY_VERSION} && -z ${ROOT} ]]; then
		rm -f "${EROOT}"/etc/ld.so.conf.d/00-cix-gpu-mali.conf
		[[ $(readlink "${EROOT}"/etc/drirc) == */libmali-cix/drirc-linlondp-zink.conf ]] && rm -f "${EROOT}"/etc/drirc
	fi
}

pkg_postrm() {
	udev_reload
}
