#!/usr/bin/env bash
set -Eeuo pipefail
source scripts/target.sh
key=$({
  printf '%s\n' "$BOARD" "$FAMILY" "$DEBIAN_IMAGE" "$DEBIAN_SNAPSHOT"
  sha256sum scripts/{checkout,target,firmware-cache}.sh docker/kernel/{Dockerfile,install.sh} build/{toolchain,debian-packages}.txt \
    "$SOC_DIR/common.conf" "$PLATFORM_DIR"/{platform.conf,firmware.sh,firmware-inputs.sh} "$BOARD_DIR/board.env"
  source "$PLATFORM_DIR/firmware-inputs.sh"
} | sha256sum)
stamp=build/artifacts/.firmware.stamp
if [[ ${1:-} != --force && $(cat "$stamp" 2>/dev/null || :) == "$key" ]] &&
    (cd build/artifacts && sha256sum --quiet -c firmware.sha256); then
  echo 'Using verified firmware cache'
  exit 0
fi
# Recipes and kernel trees are board-specific; do not publish stale artifacts.
rm -rf build/artifacts
mkdir -p build/artifacts
"${DOCKER:-docker}" run --rm --user "$(id -u):$(id -g)" \
  -e BOARD="$BOARD" -e HOME=/tmp -e JOBS="${JOBS:-$(nproc)}" -v "$PWD:/work" -w /work \
  "${FIRMWARE_IMAGE:-pikvm-$FAMILY-builder:latest}" "/work/$PLATFORM_DIR/firmware.sh"
printf '%s\n' "$key" > "$stamp"
