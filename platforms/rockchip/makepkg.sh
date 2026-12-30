# shellcheck shell=bash
kernel_pkg=${1:?}
cp "/archives/pikvm/kvmd-$KVMD_VERSION-$KVMD_PKGREL-any.pkg.tar.xz" kvmd-lowlatency/
cp "/tags/mpp-$RKMPP_TAG.tar.gz" rockchip-mpp/
cp "/tags/v4l-utils-$V4L_UTILS_TAG.tar.gz" v4l-utils-rkmpp/
cp "/tags/libv4l-rkmpp-$LIBV4L_RKMPP_TAG.tar.gz" libv4l-rkmpp/
cp "/tags/ustreamer-$USTREAMER_TAG.tar.gz" ustreamer-lowlatency/
cp /soc/platform.inc .
cp /soc/kvmd-platform/* "kvmd-platform-$BOARD/"
cp /firmware/kernel-rootfs.tar "$kernel_pkg/"
cp /firmware/{u-boot-rockchip.bin,rkbin.LICENSE} "uboot-$BOARD/"
chown -R pkgbuild:pkgbuild /tmp/work
build kvmd-lowlatency --nodeps
build ustreamer-lowlatency --nodeps # Janus runtime is installed in the target rootfs.
build rockchip-mpp
build v4l-utils-rkmpp
pacman -U --noconfirm /out/{rockchip-mpp,v4l-utils-rkmpp}-*.pkg.tar.zst
build libv4l-rkmpp
build "$kernel_pkg"
build "uboot-$BOARD"
# Data-only package: kvmd and the target kernel belong to the target, not
# the makepkg environment. pacman checks all runtime dependencies on install.
build "kvmd-platform-$BOARD" --nodeps
