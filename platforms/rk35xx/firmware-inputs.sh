# shellcheck shell=bash
# Only inputs that affect the firmware (not e.g. the Web UI package).
printf '%s\n' "$KERNEL_REF" "$KERNEL_VERSION" "$UBOOT_REF" "$UBOOT_VERSION" \
  "$RKBIN_REF" "$LT6911C_TAG" "$LT6911C_SHA256"
sha256sum "$PLATFORM_DIR/kernel.config" "$SOC_DIR/stage-kernel.sh" "$BOARD_DIR"/{stage-boot.sh,check-overlay.sh,boot/*}
