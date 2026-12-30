#!/usr/bin/env bash
set -Eeuo pipefail
export LC_ALL=C
source scripts/target.sh
docker=${DOCKER:-docker}
image=${PKG_IMAGE:-pikvm-$FAMILY-makepkg}
key=$({
  "$docker" image inspect -f '{{.Id}}' "$image"
  sha256sum < "$LOCK_DIR/arch-packages.lock"
  sha256sum config/versions.env scripts/target.sh scripts/fetch-tags.sh "$PLATFORM_DIR/makepkg.sh" scripts/makepkg.sh scripts/build-packages.sh build/artifacts/firmware.sha256
  find packages "$SOC_DIR" "$PLATFORM_DIR/packages" "$BOARD_DIR/packages" -type f -print0 | sort -z | xargs -0 sha256sum
} | sha256sum)
if [[ ${NC:-} != 1 && $(cat build/packages/.inputs 2>/dev/null || :) == "$key" ]] &&
    (cd build/packages && sha256sum --quiet -c SHA256SUMS); then
  echo 'Using verified package cache'
  exit 0
fi
out=$(mktemp -d "$PWD/build/packages.XXXXXX")
trap 'rm -rf "$out"' EXIT
"$docker" run --rm --network=none -e OWNER="$(id -u):$(id -g)" \
  -v "$PWD/build/downloads/tags:/tags:ro" \
  -e BOARD="$BOARD" -v "$PWD/$SOC_DIR:/soc:ro" -v "$PWD/$PLATFORM_DIR:/platform:ro" -v "$PWD/$BOARD_DIR:/board:ro" \
  -v "$PWD/build/arch-context/repo:/archives:ro" -v "$PWD/$LOCK_DIR/arch-packages.lock:/arch-packages.lock:ro" \
  -v "$PWD/packages:/recipes:ro" -v "$PWD/config/versions.env:/versions.env:ro" \
  -v "$PWD/build/artifacts:/firmware:ro" -v "$PWD/scripts/makepkg.sh:/makepkg.sh:ro" \
  -v "$out:/out" "$image" bash /makepkg.sh
(cd "$out" && sha256sum -c SHA256SUMS && cat packages.txt)
printf '%s\n' "$key" > "$out/.inputs"
rm -rf build/packages
mv "$out" build/packages
