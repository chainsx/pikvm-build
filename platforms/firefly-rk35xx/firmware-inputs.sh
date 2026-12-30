# shellcheck shell=bash
printf '%s\n' "$FIREFLY_KERNEL_REF" "$FIREFLY_KERNEL_VERSION" "$FIREFLY_UBOOT_REF" \
  "$FIREFLY_UBOOT_VERSION" "$RKBIN_REF" "$BLOBS_REF"
sha256sum "$PLATFORM_DIR/kernel.config" "$SOC_DIR/stage-kernel.sh" \
  "$BOARD_DIR"/{boot/*,blobs.sha256,stage-boot.sh,tests/test-boot.sh,patches/*/*.patch}
