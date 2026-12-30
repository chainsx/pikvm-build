# shellcheck shell=bash
mkdir -p "$KERNEL_STAGE_DIR/boot"
install -Dm0644 "$ROOT/$BOARD_DIR/boot/bootEnv.txt" \
  "$KERNEL_STAGE_DIR/boot/bootEnv.txt"
install -Dm0644 "$ROOT/$BOARD_DIR/boot/boot.cmd" \
  "$KERNEL_STAGE_DIR/boot/boot.cmd"
# shellcheck source=/dev/null
source "$ROOT/$BOARD_DIR/check-overlay.sh"
mkimage -A arm64 -T script -C none \
  -d "$ROOT/$BOARD_DIR/boot/boot.cmd" \
  "$KERNEL_STAGE_DIR/boot/boot.scr"
