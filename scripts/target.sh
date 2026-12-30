# shellcheck shell=bash
# Resolve the same registered target for make, direct shell use and Docker.
source config/versions.env
BOARD=${BOARD:-zero3}
[[ $BOARD =~ ^[a-z0-9][a-z0-9_-]*$ ]] || exit 2
BOARD_DIR=boards/$BOARD
source "$BOARD_DIR/board.env"
PLATFORM_DIR=platforms/$FAMILY
SOC_DIR=platforms/$SOC
source "$SOC_DIR/common.conf"
source "$PLATFORM_DIR/platform.conf"
