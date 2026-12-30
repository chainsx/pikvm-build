#!/usr/bin/env bash
set -Eeuo pipefail
source scripts/target.sh
[[ $(uname -m) == aarch64 ]] || { echo 'Native aarch64 build host required' >&2; exit 1; }
archive=vendor/build/pi-builder-$PI_BUILDER_REF.tar.gz
echo "$PI_BUILDER_SHA256  $archive" | sha256sum -c -
# Only the stage tree is populated with generated packages. Keep base
# archives, the previous result and toolbox caches across preparations.
[[ ! -L .pi-builder ]]
if [[ ! -d .pi-builder/.git ]]; then git init -q .pi-builder; fi
rm -rf .pi-builder/stages
tar -xzf "$archive" -C .pi-builder
git -C .pi-builder apply "$PWD"/patches/pi-builder/*.patch
cp -a stages/arch/. .pi-builder/stages/arch/
if [[ -d $BOARD_DIR/network ]]; then
  install -m644 -t .pi-builder/stages/arch/os "$BOARD_DIR"/network/*.network
fi

# Do not fall back to the upstream rolling "latest" tarball, even when
# reusing a previous pi-builder checkout.
stage=$BOARD_DIR/stage
if [[ ! -d $stage ]]; then stage=$SOC_DIR/stage; fi
cp -a "$stage" .pi-builder/stages/arch/board
tarball=.pi-builder/base/arch-$BOARD-$BOARD_ARCH.tar
if [[ -f $tarball ]] && echo "$ARCH_BASE_TAR_SHA256  $tarball" | sha256sum --quiet -c -; then
  exit 0
fi
archive=build/downloads/ArchLinuxARM-$ARCH_BASE_VERSION-rpi-aarch64-rootfs.tar.gz
mkdir -p build/downloads
if [[ ! -f $archive ]]; then
  curl --retry 3 -fL "${ARCH_DIST_REPO_URL%/}/os/rpi/${archive##*/}" -o "$archive.tmp"
  echo "$ARCH_BASE_SHA256  $archive.tmp" | sha256sum -c -
  mv "$archive.tmp" "$archive"
fi
echo "$ARCH_BASE_SHA256  $archive" | sha256sum -c -
gunzip -c "$archive" | .pi-builder/toolbox/mmtarfilter \
  --pax-exclude='LIBARCHIVE.xattr.security.*' --pax-exclude='SCHILY.xattr.security.*' > "$tarball.tmp"
echo "$ARCH_BASE_TAR_SHA256  $tarball.tmp" | sha256sum -c -
mv "$tarball.tmp" "$tarball"
