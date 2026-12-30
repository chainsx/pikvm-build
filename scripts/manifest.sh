#!/usr/bin/env bash
set -Eeuo pipefail
export LC_ALL=C
source scripts/target.sh
installed=$BOARD_DIR/installed.lock
if [[ ${UPDATE_LOCK:-0} == 1 ]]; then installed=$LOCK_DIR/installed.lock; fi
image=$(sed -n 's/^IMAGE=//p' .pi-builder/.built.conf)
toolbox=pi-builder.$PROJECT.toolbox
docker=${DOCKER:-docker}
cmp config/versions.env build/packages/versions.env
cmp build/artifacts/firmware.sha256 build/packages/firmware.sha256
"$docker" run --rm -i --network=none --read-only --tmpfs /run --tmpfs /tmp -e SOURCE_DISTRO="$SOURCE_DISTRO" \
  -e BOARD="$BOARD" -e BOOT_FDT_FILE="$BOOT_FDT_FILE" -v "$PWD/$SOC_DIR/tests:/soc-tests:ro" \
  -v "$PWD/$BOARD_DIR/verify.sh:/verify-board.sh:ro" \
  -e ROOT_PASSWD -e WEBUI_ADMIN_PASSWD -e IPMI_ADMIN_PASSWD \
  -v "$PWD/$BOARD_DIR/tests:/board-tests:ro" \
  -v "$PWD/$LOCK_DIR/arch-packages.lock:/expected-arch:ro" \
  -v "$PWD/build/packages/SHA256SUMS:/expected:ro" "$image" bash < scripts/verify-rootfs.sh
mkdir -p build/manifest
if [[ -f build/manifest/build.env ]] && ! grep -Fxq "BOARD=$BOARD" build/manifest/build.env; then
  find build/manifest -maxdepth 1 -name '*.img*.sha256' -delete
fi
scripts/fetch-tags.sh --list > build/manifest/tag-sources.lock
boot_src=$(scripts/package-versions.sh | awk -v p="uboot-$BOARD" '$1==p {print $3}')
if [[ $boot_src == refs/tags/* ]]; then
  echo "$BOOT_SOURCE $boot_src $(cat build/artifacts/u-boot-ref)" >> build/manifest/tag-sources.lock
else
  [[ $boot_src == "$(cat build/artifacts/u-boot-ref)" ]]
fi
{
  echo "$KERNEL_SOURCE $(cat build/artifacts/kernel-ref)"
  echo "$BOOT_SOURCE $(cat build/artifacts/u-boot-ref)"
  echo "$RKBIN_SOURCE $RKBIN_REF"
  if [[ -f $BOARD_DIR/blobs.sha256 ]]; then
    echo "$BLOBS_SOURCE $BLOBS_REF"
  fi
} > build/manifest/firmware-sources.lock
"$docker" run --rm --network=none "$image" pacman -Q | sort > build/manifest/installed.txt
"$docker" run --rm --network=none "$toolbox" pacman -Q | sort > build/manifest/toolbox.txt
"$docker" run --rm --network=none "$PKG_IMAGE" pacman -Q | sort | cmp build/packages/build-deps.txt -
"$docker" run --rm --network=none "$FIRMWARE_IMAGE" -c 'dpkg-query -W' | cmp build/toolchain.txt -
"$docker" run --rm --network=none "$FIRMWARE_IMAGE" -c 'cat /debian-packages.lock' | cmp "$LOCK_DIR/debian-packages.lock" -
scripts/check-lock.sh build/manifest/installed.txt "$installed"
scripts/check-lock.sh build/manifest/toolbox.txt "$LOCK_DIR/toolbox.lock"
cp "$installed" "$LOCK_DIR"/{arch-packages,debian-packages,toolbox,build-deps,toolchain}.lock build/manifest/
cp build/packages/{versions.env,packages.txt,build-deps.txt,kernel-release,SHA256SUMS,firmware.sha256} build/manifest/
# The Git revision alone isn't sufficient for local (uncommitted) builds.
{
  printf 'BOARD=%s\nFAMILY=%s\nARCH=%s\n' "$BOARD" "$FAMILY" "$BOARD_ARCH"
  echo "PROJECT_REF=$(git rev-parse HEAD)"
  echo "BUILDER_ID=$($docker image inspect -f '{{.Id}}' "$image")"
  echo "TOOLBOX_ID=$($docker image inspect -f '{{.Id}}' "$toolbox")"
  echo "MAKEPKG_ID=$($docker image inspect -f '{{.Id}}' "$PKG_IMAGE")"
  echo "TOOLCHAIN_ID=$($docker image inspect -f '{{.Id}}' "$FIRMWARE_IMAGE")"
} > build/manifest/build.env
git ls-files -coz --exclude-standard -- Makefile build_all.mk print_targets.py .github/workflows \
  vendor boards platforms config disk docker packages patches scripts stages tools | \
  sort -zu | while IFS= read -r -d '' path; do
    # git ls-files also returns tracked files removed from the worktree.
    if [[ -e $path || -L $path ]]; then printf '%s\0' "$path"; fi
  done | xargs -0 sha256sum > build/manifest/inputs.sha256
