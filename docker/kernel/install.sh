#!/usr/bin/env bash
set -Eeuo pipefail
[[ $DEBIAN_SNAPSHOT =~ ^[0-9]{8}T[0-9]{6}Z$ ]]
# A historical Release may be expired. Still require the Debian archive signature
# and the authenticated hashes of the indexes and every .deb.
rm -f /etc/apt/sources.list /etc/apt/sources.list.d/*
for archive in debian debian-security; do
  suites='bookworm bookworm-updates'
  if [[ $archive == debian-security ]]; then suites=bookworm-security; fi
  cat >> /etc/apt/sources.list.d/snapshot.sources <<END
Types: deb
URIs: http://snapshot.debian.org/archive/$archive/$DEBIAN_SNAPSHOT/
Suites: $suites
Components: main
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
Check-Valid-Until: no

END
done
apt-get -o Acquire::Retries=3 update --error-on=any
if [[ $UPDATE_LOCK == 1 ]]; then
  packages=(bc bison build-essential ca-certificates cpio device-tree-compiler
    dosfstools flex gcc-aarch64-linux-gnu gcc-arm-linux-gnueabihf
    git kmod libelf-dev libgnutls28-dev libssl-dev make u-boot-tools
    openssl pahole python3 python3-dev python3-setuptools python3-pyelftools
    rsync swig tar xz-utils)
else
  # Pin the entire closure, including epochs, architecture and Debian revisions.
  mapfile -t packages < <(awk '{print $1 "=" $2}' /tmp/toolchain.lock)
  [[ ${#packages[@]} -gt 0 ]]
fi
# Compare the whole proposed transaction before unpacking anything. This also
# rejects a new implicit dependency or a rebuild under the same version.
args=(install -y --no-remove --no-install-recommends "${packages[@]}")
apt-get -o Acquire::Retries=3 --download-only "${args[@]}"
(cd /var/cache/apt/archives && sha256sum ./*.deb) > /debian-packages.lock
if [[ $UPDATE_LOCK != 1 ]]; then
  diff -u /tmp/debian-packages.lock /debian-packages.lock
fi
apt-get --no-download "${args[@]}"
rm -rf /var/lib/apt/lists/*
