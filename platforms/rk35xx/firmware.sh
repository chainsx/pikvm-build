#!/usr/bin/env bash
# Build the board firmware consumed by the PiKVM pi-builder image stage.
# Sources are pinned to the release tags and revisions in config/versions.env.
set -Eeuo pipefail
export LC_ALL=C

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
BUILD_DIR=${BUILD_DIR:-$ROOT/build}
SOURCE_DIR=$BUILD_DIR/sources
ARTIFACT_DIR=$BUILD_DIR/artifacts
KERNEL_SOURCE_DIR=$SOURCE_DIR/linux-rockchip
UBOOT_SOURCE_DIR=$SOURCE_DIR/u-boot-mainline
RKBIN_SOURCE_DIR=$SOURCE_DIR/rkbin
KERNEL_OBJ_DIR=$BUILD_DIR/kernel-obj
UBOOT_OBJ_DIR=$BUILD_DIR/u-boot-obj
KERNEL_STAGE_DIR=$BUILD_DIR/kernel-rootfs
JOBS=${JOBS:-$(nproc)}

cd "$ROOT"
source scripts/target.sh
checkout() {
  "$ROOT/scripts/checkout.sh" "$@"
  git -C "$3" clean -fdx -q
}

mkdir -p "$SOURCE_DIR" "$ARTIFACT_DIR"
checkout "$KERNEL_SOURCE" "$KERNEL_REF" "$KERNEL_SOURCE_DIR"
checkout "$BOOT_SOURCE" "$UBOOT_REF" "$UBOOT_SOURCE_DIR"
checkout "$RKBIN_SOURCE" "$RKBIN_REF" "$RKBIN_SOURCE_DIR"
# Use exactly the same verified tag archive as the DKMS package.
lt_archive="$BUILD_DIR/downloads/tags/lt6911c-dkms-$LT6911C_TAG.tar.gz"
echo "$LT6911C_SHA256  $lt_archive" | sha256sum -c -

# The pinned vendor kernel already contains the RK BSP patches. Keep the
# kernel config as a tracked input so the capture and V4L2 options do
# not depend on the host distribution.
# Kbuild handles incremental config changes; never mix objects across commits.
if [[ $(cat "$KERNEL_OBJ_DIR/.source-ref" 2>/dev/null || :) != "$KERNEL_REF" ]]; then
  rm -rf "$KERNEL_OBJ_DIR"
fi
rm -rf "$KERNEL_STAGE_DIR"
mkdir -p "$KERNEL_OBJ_DIR" "$KERNEL_STAGE_DIR"
echo "$KERNEL_REF" > "$KERNEL_OBJ_DIR/.source-ref"
cp "$ROOT/$PLATFORM_DIR/kernel.config" "$KERNEL_OBJ_DIR/.config"
make -C "$KERNEL_SOURCE_DIR" O="$KERNEL_OBJ_DIR" ARCH=arm64 \
  CROSS_COMPILE=aarch64-linux-gnu- olddefconfig
# DKMS on the target deliberately matches the vendor-kernel ABI.
if grep -q '^CONFIG_LOCALVERSION=' "$KERNEL_OBJ_DIR/.config"; then
  sed -i 's/^CONFIG_LOCALVERSION=.*/CONFIG_LOCALVERSION="-vendor-rk35xx"/' "$KERNEL_OBJ_DIR/.config"
else
  printf '%s\n' 'CONFIG_LOCALVERSION="-vendor-rk35xx"' >> "$KERNEL_OBJ_DIR/.config"
fi
if grep -q '^CONFIG_LOCALVERSION_AUTO=' "$KERNEL_OBJ_DIR/.config"; then
  sed -i 's/^CONFIG_LOCALVERSION_AUTO=.*/# CONFIG_LOCALVERSION_AUTO is not set/' "$KERNEL_OBJ_DIR/.config"
else
  printf '%s\n' '# CONFIG_LOCALVERSION_AUTO is not set' >> "$KERNEL_OBJ_DIR/.config"
fi
make -C "$KERNEL_SOURCE_DIR" O="$KERNEL_OBJ_DIR" ARCH=arm64 \
  CROSS_COMPILE=aarch64-linux-gnu- olddefconfig
make -C "$KERNEL_SOURCE_DIR" O="$KERNEL_OBJ_DIR" ARCH=arm64 \
  CROSS_COMPILE=aarch64-linux-gnu- -j"$JOBS" Image modules \
  "$BOOT_FDT_FILE"

kernel_release=$(make -s -C "$KERNEL_SOURCE_DIR" O="$KERNEL_OBJ_DIR" ARCH=arm64 kernelrelease)
[[ $kernel_release == "$KERNEL_VERSION-vendor-rk35xx" ]] || {
  echo "Kernel release $kernel_release does not match versions.env" >&2; exit 1;
}
printf 'Building kernel %s\n' "$kernel_release"
make -C "$KERNEL_SOURCE_DIR" O="$KERNEL_OBJ_DIR" ARCH=arm64 \
  CROSS_COMPILE=aarch64-linux-gnu- INSTALL_MOD_PATH="$KERNEL_STAGE_DIR" \
  INSTALL_MOD_STRIP=1 modules_install
# shellcheck source=platforms/rockchip/stage-kernel.sh
source "$ROOT/$SOC_DIR/stage-kernel.sh"

# This board uses mainline SPL and U-Boot even with the 6.1 BSP.
# Binman assembles both the DDR/SPL loader and the BL31/U-Boot FIT.
rm -rf "$UBOOT_OBJ_DIR"
mkdir -p "$UBOOT_OBJ_DIR"
SOURCE_DATE_EPOCH=$(git -C "$UBOOT_SOURCE_DIR" show -s --format=%ct HEAD)
export SOURCE_DATE_EPOCH
make -C "$UBOOT_SOURCE_DIR" O="$UBOOT_OBJ_DIR" \
  CROSS_COMPILE=aarch64-linux-gnu- "$BOOTCONFIG"
make -C "$UBOOT_SOURCE_DIR" O="$UBOOT_OBJ_DIR" \
  CROSS_COMPILE=aarch64-linux-gnu- LOCALVERSION= BINMAN_ALLOW_MISSING= \
  ROCKCHIP_TPL="$RKBIN_SOURCE_DIR/$DDR_BLOB" BL31="$RKBIN_SOURCE_DIR/$BL31_BLOB" \
  -j"$JOBS" all

# Verify the effective boot path, including the control DTB and the default
# FIT configuration used if SPL cannot identify the board via SARADC.
cd "$UBOOT_OBJ_DIR"
for option in NO_NET HUSH_PARSER CMD_MMC CMD_FS_GENERIC CMD_FAT EFI_PARTITION \
    LEGACY_IMAGE_FORMAT CMD_SOURCE CMD_PART CMD_IMPORTENV CMD_FDT OF_LIBFDT_OVERLAY CMD_BOOTI; do
  grep -Fxq "CONFIG_$option=y" .config || { echo "Missing CONFIG_$option" >&2; exit 1; }
done
sd=$(fdtget -t s u-boot.dtb /aliases mmc1)
order=$(fdtget -t s spl/u-boot-spl.dtb /chosen u-boot,spl-boot-order)
conf=/configurations/$(fdtget -t s u-boot.itb /configurations default)
if [[ $sd != /mmc@fe2b0000 || $order != "same-as-spl $sd "* ||
      $(fdtget -t s u-boot.dtb /aliases ethernet0) != /ethernet@fe010000 ||
      $(fdtget -t u -d 0 u-boot.dtb /config bootdelay) != 0 ||
      $(fdtget -t s -d default u-boot.dtb /config bootcmd) != default ||
      $(fdtget -t s u-boot.itb "$conf" description) != "${UBOOT_CONTROL_DT:?}.dtb" ||
      $(fdtget -t s u-boot.itb "$conf" firmware) != atf-1 ||
      $(fdtget -t s u-boot.itb "$conf" loadables) != 'u-boot atf-'* ]] ||
    grep -Eq '^CONFIG_(BOOTSTD|USE_PREBOOT|VIDEO|NET|NET_LWIP)=y$' .config; then
  echo 'Unexpected control DTB, FIT or boot order' >&2; exit 1
fi
grep -aFq "U-Boot SPL $UBOOT_VERSION-pikvm" idbloader.img
grep -aFq "U-Boot $UBOOT_VERSION-pikvm" u-boot.itb
grep -azFxq 'bootdelay=0' u-boot.itb
grep -aFq 'load mmc 1:1 ${scriptaddr} boot.scr' u-boot.itb
# Reject generic distribution detection strings before packaging or uploading.
if grep -aiFq -- "$SOURCE_DISTRO" u-boot-rockchip.bin; then
  echo 'Unexpected source distribution name in U-Boot' >&2; exit 1
fi

# Match the compiled SPL sector to the actual FIT in the combined image.
# Sector 64 follows the GPT; the first partition begins at 16 MiB.
sector=$(sed -n 's/^CONFIG_SYS_MMCSD_RAW_MODE_U_BOOT_SECTOR=//p' .config)
[[ $sector =~ ^0x[0-9a-fA-F]+$ ]]
offset=$(( (sector - BOOT_SECTOR) * 512 ))
(( $(stat -c %s idbloader.img) <= offset ))
(( BOOT_SECTOR * 512 + $(stat -c %s u-boot-rockchip.bin) <= 16 * 1024 * 1024 ))
cmp -n "$(stat -c %s idbloader.img)" idbloader.img u-boot-rockchip.bin
cmp -n "$(stat -c %s u-boot.itb)" u-boot.itb u-boot-rockchip.bin 0 "$offset"
install -m0644 u-boot-rockchip.bin "$ARTIFACT_DIR/"
cd "$ARTIFACT_DIR"
rm -f idbloader.img u-boot.itb
printf '%s\n' "$UBOOT_REF" > u-boot-ref
printf '%s\n' "$KERNEL_REF" > kernel-ref
install -m0644 "$RKBIN_SOURCE_DIR/LICENSE" rkbin.LICENSE
sha256sum u-boot-rockchip.bin > u-boot-rockchip.bin.sha256
sha256sum kernel-rootfs.tar kernel-release kernel-ref u-boot-ref u-boot-rockchip.bin u-boot-rockchip.bin.sha256 \
  rkbin.LICENSE > firmware.sha256
