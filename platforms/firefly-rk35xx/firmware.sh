#!/usr/bin/env bash
# Native ARM64 build in the pinned firmware container, from the checkout root.
set -Eeuo pipefail
ROOT=$PWD
source scripts/target.sh
JOBS=${JOBS:-$(nproc)}
ARTIFACT_DIR=$ROOT/build/artifacts
KERNEL_SOURCE_DIR=$ROOT/build/sources/kernel-firefly-rk356x-vendor
UBOOT_SOURCE_DIR=$ROOT/build/sources/u-boot-mainline
UBOOT_OBJ_DIR=$ROOT/build/firefly-u-boot-obj
RKBIN_SOURCE_DIR=$ROOT/build/sources/rkbin
KERNEL_OBJ_DIR=$ROOT/build/firefly-kernel-obj
KERNEL_STAGE_DIR=$ROOT/build/firefly-kernel-rootfs

mkdir -p build/sources "$ARTIFACT_DIR"
scripts/checkout.sh "$RKBIN_SOURCE" "$RKBIN_REF" "$RKBIN_SOURCE_DIR"
scripts/checkout.sh "$KERNEL_SOURCE" "$FIREFLY_KERNEL_REF" "$KERNEL_SOURCE_DIR"
scripts/checkout.sh "$BOOT_SOURCE" "$FIREFLY_UBOOT_REF" "$UBOOT_SOURCE_DIR"
# Clear generated files in the managed source caches, including stale FITs.
for tree in "$KERNEL_SOURCE_DIR" "$UBOOT_SOURCE_DIR" "$RKBIN_SOURCE_DIR"; do
  git -C "$tree" clean -fdx -q
done
if [[ $(cat "$KERNEL_OBJ_DIR/.source-ref" 2>/dev/null || :) != "$FIREFLY_KERNEL_REF" ]]; then
  rm -rf "$KERNEL_OBJ_DIR"
fi
rm -rf "$KERNEL_STAGE_DIR"
mkdir -p "$KERNEL_OBJ_DIR" "$KERNEL_STAGE_DIR"
echo "$FIREFLY_KERNEL_REF" > "$KERNEL_OBJ_DIR/.source-ref"
cp "$PLATFORM_DIR/kernel.config" "$KERNEL_OBJ_DIR/.config"
export CROSS_COMPILE=aarch64-linux-gnu-
export KBUILD_BUILD_USER=pikvm KBUILD_BUILD_HOST=builder KBUILD_BUILD_VERSION=1
KBUILD_BUILD_TIMESTAMP=$(git -C "$KERNEL_SOURCE_DIR" show -s --format=%cD HEAD)
export KBUILD_BUILD_TIMESTAMP
kmake() {
  make -C "$KERNEL_SOURCE_DIR" O="$KERNEL_OBJ_DIR" ARCH=arm64 LOCALVERSION= "$@"
}
kmake olddefconfig
for option in SERIAL_EARLYCON SERIAL_8250_CONSOLE SERIAL_8250_DW MMC_BLOCK ROCKCHIP_IODOMAIN MMC_DW_ROCKCHIP MMC_SDHCI_OF_DWCMSHC EXT4_FS EFI_PARTITION \
    USB_DWC3_DUAL_ROLE USB_CONFIGFS_F_HID USB_CONFIGFS_MASS_STORAGE VIDEO_ROCKCHIP_CIF \
    VIDEO_RK628_CSI VIDEO_V4L2_SUBDEV_API PHY_ROCKCHIP_CSI2_DPHY DMABUF_HEAPS_CMA \
    ROCKCHIP_MPP_SERVICE ROCKCHIP_MPP_RKVENC ROCKCHIP_MPP_VEPU2; do
  grep -Fxq "CONFIG_$option=y" "$KERNEL_OBJ_DIR/.config" || { echo "Missing CONFIG_$option" >&2; exit 1; }
done
kmake -j"$JOBS" Image modules "$BOOT_FDT_FILE"
kernel_release=$(cat "$KERNEL_OBJ_DIR/include/config/kernel.release")
[[ $kernel_release == "$FIREFLY_KERNEL_VERSION-$FAMILY" ]]
for handler in rk628_csi_probe rk628_csi_query_dv_timings rkcif_{query,g,s}_dv_timings rkcif_hdmi_notify; do
  grep -q " $handler\$" "$KERNEL_OBJ_DIR/System.map"
done
kmake INSTALL_MOD_PATH="$KERNEL_STAGE_DIR" INSTALL_MOD_STRIP=1 modules_install

# Build both FIT slots from the same binman template, out of tree.
rm -rf "$UBOOT_OBJ_DIR"
SOURCE_DATE_EPOCH=$(git -C "$UBOOT_SOURCE_DIR" show -s --format=%ct HEAD)
export SOURCE_DATE_EPOCH
make -C "$UBOOT_SOURCE_DIR" O="$UBOOT_OBJ_DIR" "$BOOTCONFIG"
make -C "$UBOOT_SOURCE_DIR" O="$UBOOT_OBJ_DIR" LOCALVERSION= BINMAN_ALLOW_MISSING= \
  ROCKCHIP_TPL="$RKBIN_SOURCE_DIR/$DDR_BLOB" BL31="$RKBIN_SOURCE_DIR/$BL31_BLOB" \
  TEE="$RKBIN_SOURCE_DIR/$BL32_BLOB" -j"$JOBS" all
cd "$UBOOT_OBJ_DIR"
for option in HUSH_PARSER CMD_ECHO CMD_MMC MMC_SDHCI_ROCKCHIP CMD_PART CMD_SOURCE CMD_IMPORTENV \
    CMD_FS_GENERIC CMD_BOOTI CMD_FAT CMD_FDT CMD_ENV_EXISTS EFI_PARTITION PARTITION_UUIDS \
    LEGACY_IMAGE_FORMAT FIREFLY_LEGACY_SCRIPT SPL_ATF SPL_FIT_SIGNATURE SPL_SHA256 SPL_LOAD_FIT \
    SPL_ROCKCHIP_COMMON_BOARD SPL_BLK SPL_OF_LIBFDT SYS_MMCSD_RAW_MODE_U_BOOT_USE_SECTOR; do
  grep -Fxq "CONFIG_$option=y" .config || { echo "Missing CONFIG_$option" >&2; exit 1; }
done
grep -Fxq 'CONFIG_SYS_MMCSD_RAW_MODE_U_BOOT_SECTOR=0x4000' .config
grep -Fxq 'CONFIG_SYS_MMCSD_RAW_MODE_U_BOOT_SECTOR_BACKUP=0x6000' .config
grep -Fxq '# CONFIG_SYS_MMCSD_RAW_MODE_U_BOOT_USE_PARTITION is not set' .config
grep -aFq "U-Boot SPL $FIREFLY_UBOOT_VERSION-pikvm" idbloader.img
grep -aFq "U-Boot $FIREFLY_UBOOT_VERSION-pikvm" u-boot.itb
[[ $(fdtget u-boot.itb /configurations/config-1 description) == "${UBOOT_CONTROL_DT:?}.dtb" ]]
[[ $(fdtget spl/u-boot-spl.dtb /chosen u-boot,spl-boot-order) == 'same-as-spl /mmc@fe2b0000 /mmc@fe310000' ]]
(( $(stat -c %s idbloader.img) <= (0x4000 - BOOT_SECTOR) * 512 ))
(( $(stat -c %s "$BOOT_IMAGE") <= 16 * 1024 * 1024 - BOOT_SECTOR * 512 ))
"$ROOT/$BOARD_DIR/tests/test-boot.sh" "$PWD/$BOOT_IMAGE"
install -m644 "$BOOT_IMAGE" "$ARTIFACT_DIR/"

# Package the kernel with boot.scr from the matching PiKVM mkimage.
cd "$ROOT"
# shellcheck source=platforms/rockchip/stage-kernel.sh
source "$ROOT/$SOC_DIR/stage-kernel.sh"
cd "$ARTIFACT_DIR"
printf '%s\n' "$FIREFLY_UBOOT_REF" > u-boot-ref
printf '%s\n' "$FIREFLY_KERNEL_REF" > kernel-ref
install -m644 "$RKBIN_SOURCE_DIR/LICENSE" rkbin.LICENSE
sha256sum "$BOOT_IMAGE" > "$BOOT_IMAGE.sha256"
sha256sum kernel-rootfs.tar kernel-release kernel-ref u-boot-ref "$BOOT_IMAGE" "$BOOT_IMAGE.sha256" \
  rkbin.LICENSE > firmware.sha256
