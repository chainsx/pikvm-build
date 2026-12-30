#!/usr/bin/env bash
# Exercise resolution failures without touching the checkout's real cache or network.
set -Eeuo pipefail
check=$PWD/scripts/arch-lock.py
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
export ARCH_DIST_REPO_URL=file://$work/mirror ARCH_PIKVM_REPO_URL=file://$work/vendor ARCH_PIKVM_REPO_BOARD=rpi4
mkdir -p mirror/aarch64/core vendor/rpi4-aarch64
archive=demo-1:1.0-2-aarch64.pkg.tar.xz
file=vendor/rpi4-aarch64/$archive
cache=build/downloads/arch/pikvm/$archive
printf 'locked' > "$file"
printf 'detached' > "$file.sig"
echo "demo 1:1.0-2 pikvm $(sha256sum "$file" | cut -d' ' -f1) $archive" > packages.lock
reject() {
  if "$check" --fetch "$1" > output 2>&1; then
    echo "Unexpected success: $2" >&2
    exit 1
  fi
}
sed 's/1:1.0-2/1:2.0-1/' packages.lock > wrong.lock
reject wrong.lock 'version/filename mismatch'
sed 's/ pikvm / core /' packages.lock > wrong.lock
reject wrong.lock 'different repository'
cat packages.lock packages.lock > wrong.lock
reject wrong.lock 'duplicate package'
"$check" --fetch packages.lock
cmp "$cache" "$file"
# The mirror now has only a new release. Reuse the verified old cache, never
# follow the newer release or accept a modified package at the old filename.
mv "$file" vendor/rpi4-aarch64/demo-1:2.0-1-aarch64.pkg.tar.xz
"$check" --fetch packages.lock
printf 'tampered' > "$cache"
reject packages.lock 'corrupted local cache'
rm -f "$cache" "$cache.sig"
reject packages.lock 'missing exact version'
printf 'repacked' > "$file"
reject packages.lock 'same filename, different content'
printf 'locked' > "$file"
rm "$file.sig"
reject packages.lock 'missing signature'

# A rolling mirror has retired this Arch release. The exact saved package
# and signature must work offline, and a cache hit must not mask damage.
saved=vendor/arch/extra/$archive
mkdir -p vendor/arch/extra build/downloads/arch/extra
sed 's/ pikvm / extra /' packages.lock > retired.lock
reject "$check" --fetch retired.lock
printf 'locked' > "$saved"
printf 'detached' > "$saved.sig"
env -u ARCH_DIST_REPO_URL "$check" --fetch retired.lock
cmp "$saved" "build/arch-context/repo/extra/$archive"
cmp "$saved.sig" "build/arch-context/repo/extra/$archive.sig"
cp "$saved" "$saved.sig" build/downloads/arch/extra/
mv "$saved.sig" "$saved.sig.missing"
reject "$check" --fetch retired.lock
mv "$saved.sig.missing" "$saved.sig"
printf 'changed' > "$saved"
reject "$check" --fetch retired.lock
rm "$saved"
reject "$check" --fetch retired.lock

# Official inputs for the private adapters must survive a missing mirror,
# and cache contents must not hide a corrupted vendored copy.
mkdir -p vendor/pikvm
bundled=vendor/pikvm/kvmd-1-1-any.pkg.tar.xz
printf 'source' > "$bundled"
printf 'detached' > "$bundled.sig"
echo "kvmd 1-1 pikvm $(sha256sum "$bundled" | cut -d' ' -f1) ${bundled##*/}" > snapshot.lock
env -u ARCH_PIKVM_REPO_URL -u ARCH_PIKVM_REPO_BOARD "$check" --fetch snapshot.lock
cmp "$bundled" "build/arch-context/repo/pikvm/${bundled##*/}"
: > "$bundled.sig"
reject snapshot.lock 'empty bundled signature'
printf 'detached' > "$bundled.sig"
mv "$bundled.sig" "${bundled}.missing"
reject snapshot.lock 'missing bundled signature'
mv "${bundled}.missing" "$bundled.sig"
printf 'changed' > "$bundled"
reject snapshot.lock 'modified bundled package'

# Shared archives must cover board-specific dependencies, but not require
# every target to install them. No unused or conflicting versions allowed.
mkdir -p config scripts boards/{one,two}
touch boards/{one,two}/board.env
printf '#!/bin/sh\necho "test-$BOARD 1-1 local"\n' > scripts/package-versions.sh
chmod +x scripts/package-versions.sh
printf 'demo 1:1.0-2\n' | tee config/build-deps.lock > config/toolbox.lock
printf 'test-one 1-1\n' > boards/one/installed.lock
printf 'test-two 1-1\nextra-tool 1-1\n' > boards/two/installed.lock
sed 's/demo-1:1.0-2/extra-tool-1-1/;s/demo 1:1.0-2/extra-tool 1-1/' packages.lock >> config/archives.lock
cat packages.lock >> config/archives.lock
export BOARD=one
"$check" config/archives.lock --check-manifests
for bad in 'extra-tool 2-1' ''; do
  printf 'test-two 1-1\n%s' "$bad" > boards/two/installed.lock
  if "$check" config/archives.lock --check-manifests > output 2>&1; then
    echo 'Accepted inconsistent multi-board manifest' >&2
    exit 1
  fi
done
printf 'test-two 1-1\nextra-tool 1-1\nkvmd 1-1\n' > boards/two/installed.lock
cat snapshot.lock >> config/archives.lock
if "$check" config/archives.lock --check-manifests > output 2>&1; then
  echo 'Accepted a modified bundled package in manifest-only mode' >&2
  exit 1
fi
printf 'source' > "$bundled"
"$check" config/archives.lock --check-manifests
echo 'Archive lock tests passed'
