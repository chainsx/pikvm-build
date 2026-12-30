#!/usr/bin/env bash
# Used both by the explicit resolver and by pacman against the locked file repo.
set -Eeuo pipefail
certs=(openssl p11-kit archlinux-keyring ca-certificates ca-certificates-mozilla ca-certificates-utils)
makepkg=(base-devel dkms cmake meson ninja git libdrm libjpeg-turbo libevent libbsd)
toolbox=("${certs[@]}" arp-scan python python-dask parted dosfstools rsync xz)
os=("${certs[@]}" base base-devel man vim colordiff tree wget unzip unrar htop nmap ethtool
    iftop iotop dysk strace usbutils pciutils lsof git jshon rng-tools bc screen dosfstools
    linux-firmware kmod device-mapper util-linux jfsutils xfsprogs)
pikvm=(dkms kvmd kvmd-webterm kvmd-fan tesseract tesseract-data-eng pastebinit tmux
       vi-vim-symlink nano-syntax-highlighting pwgen avahi hostapd v4l-utils)

case "$1" in
  resolve)
    # Only make update-lock runs this branch in a fresh, disposable base.
    echo "Server = ${ARCH_DIST_REPO_URL%/}/\$arch/\$repo" > /etc/pacman.d/mirrorlist
    printf '\n[pikvm]\nServer = %s/%s-aarch64\n' "${ARCH_PIKVM_REPO_URL%/}" "$ARCH_PIKVM_REPO_BOARD" >> /etc/pacman.conf
    sed -i 's/^#DisableSandbox/DisableSandbox/' /etc/pacman.conf
    pacman -Syy --noconfirm >&2
    # Include packages retained from the rootfs and the last three pi-builder stages.
    pacman -Qnq > /tmp/base-packages
    mapfile -t base < /tmp/base-packages
    pacman -Sup --noconfirm --ask=4 --print-format '%n %v %r %h %f' "${base[@]}" \
      "${makepkg[@]}" "${toolbox[@]}" "${os[@]}" "${pikvm[@]}" \
      pistat watchdog mkinitcpio-rootdelay | LC_ALL=C sort -u
    ;;
  makepkg|toolbox|os|pikvm)
    declare -n targets="$1"
    pacman -S --needed --noconfirm --ask=4 "${targets[@]}"
    rm -rf /var/cache/pacman/pkg/*
    ;;
  *) exit 2 ;;
esac
