#!/usr/bin/env bash
# Runs inside the disposable native ARM64 package builder. Only pacman runs
# as root. Never chown or write into the host's checkout.
set -Eeuo pipefail
export LC_ALL=C
[[ $(uname -m) == aarch64 ]]
cd /tmp
mkdir work
for recipes in /recipes /soc/packages /platform/packages /board/packages; do
  for dir in "$recipes"/*; do
    [[ ! -e work/${dir##*/} ]] || { echo "Duplicate recipe: $dir" >&2; exit 1; }
    cp -r "$dir" work/
  done
done
cd work
cp /versions.env /firmware/firmware.sha256 .
source /versions.env
pacman -Q | sort > /out/build-deps.txt

build() {
  local name=$1
  shift
  (cd "$name" && runuser -u pkgbuild -- env PKGEXT=.pkg.tar.zst makepkg --noconfirm --clean "$@")
  local files=("$name"/*.pkg.tar.zst)
  [[ ${#files[@]} == 1 && $(pacman -Qp "${files[0]}" 2>/dev/null | cut -d' ' -f1) == "$name" ]]
  cp "${files[0]}" /out/
}

source /platform/makepkg.sh
cd /out
pacman -Qp ./*.pkg.tar.zst | sort > packages.txt
cp /versions.env /firmware/kernel-release /firmware/firmware.sha256 .
sha256sum *.pkg.tar.zst *.txt versions.env kernel-release firmware.sha256 > SHA256SUMS
chown "$OWNER" ./*
