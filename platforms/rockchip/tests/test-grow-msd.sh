#!/usr/bin/env bash
# Inside a disposable container only. /image is a read-only bind mount.
set -Eeuo pipefail
export LC_ALL=C
[[ -f /.dockerenv && -f /image && ! -e /tmp/card ]]
[[ $(stat -c %s /image) == $((4095 * 1024 * 1024)) ]]
sfdisk --verify /image
cp --sparse=always /image /tmp/card
truncate -s 8G /tmp/card
# Docker may have stale or missing partition nodes. Populate the container's
# private /dev from sysfs, only for the loop we allocate for the scratch copy.
free=$(losetup -f)
[[ $free =~ ^/dev/loop([0-9]+)$ ]]
if [[ ! -b $free ]]; then mknod "$free" b 7 "${BASH_REMATCH[1]}"; fi
disk=$(losetup -fP --show /tmp/card)
trap 'umount -R /mnt || :; losetup -d "$disk"' EXIT
[[ $disk =~ ^/dev/loop[0-9]+$ && $(losetup -j /tmp/card) == "$disk:"* ]]
for n in 1 2 3 4; do
  part=${disk}p$n
  IFS=: read -r major minor < "/sys/class/block/${part##*/}/dev"
  rm -f "$part"
  mknod "$part" b "$major" "$minor"
done
mount -o ro "${disk}p3" /mnt
[[ ! -e /mnt/.dockerenv && ! -e /mnt/run/.containerenv ]]
mount -o ro "${disk}p1" /mnt/boot
mount -o ro "${disk}p4" /mnt/var/lib/kvmd/msd
for dir in proc sys; do
  mount --bind "/$dir" "/mnt/$dir"
  mount -o remount,bind,ro "/mnt/$dir"
done
for dir in dev run tmp; do mount -t tmpfs tmpfs "/mnt/$dir"; done
# Give the chroot only the allocated loop and its partitions.
for node in "$disk" "$disk"p{1..4} /dev/{null,zero,random,urandom}; do cp -a "$node" /mnt/dev/; done
ln -s /proc/self/fd /mnt/dev/fd
msd=/mnt/var/lib/kvmd/msd
grow() { chroot /mnt /usr/lib/pikvm/grow-msd; }
# Compare the actual FAT files with the verified rootfs used to create it.
[[ ! -e /mnt/boot/extlinux/extlinux.conf ]]
for file in boot.cmd boot.scr bootEnv.txt; do
  cmp "/boot/$file" "/mnt/boot/$file"
done
grep -aFq ' bootEnv.txt;' /mnt/boot/boot.scr
if [[ -s /boot/rk-kernel.dtb ]]; then
  for file in Image rk-kernel.dtb "dtb/$(awk '$1 == "setenv" && $2 == "fdtfile" {print $3}' /boot/boot.cmd)"; do
    cmp "/boot/$file" "/mnt/boot/$file"
  done
fi
[[ $(cat /mnt/boot/pikvm.txt) == FIRST_BOOT=1 ]]
[[ ! -e /mnt/boot/pikvm-reboot.txt && ! -d /mnt/boot/pikvm-scripts.d ]]
# Without the expected PST mount, fail before writing the table.
sfdisk --dump "$disk" >/tmp/before
if grow 2>/tmp/error; then exit 1; fi
grep -F 'unexpected mount for PIPST' /tmp/error
sfdisk --dump "$disk" | cmp /tmp/before -
mount -o ro "${disk}p2" /mnt/var/lib/kvmd/pst
mount -o remount,rw "$msd"
echo preserved > "$msd/probe"
mount -o remount,ro "$msd"
uuid=$(blkid -p -s UUID -o value "${disk}p4")
# Exercise PiKVM provisioning on the disposable card, including removal of
# the first-boot marker. No systemd manager or real hardware is required.
chroot /mnt /usr/lib/pikvm/bootconfig --do-the-thing
[[ ! -e /mnt/boot/pikvm.txt && -s /mnt/etc/machine-id ]]
[[ -s /mnt/etc/ssh/ssh_host_ed25519_key && -s /mnt/etc/kvmd/nginx/ssl/server.crt ]]
sfdisk --verify "$disk"
sfdisk --dump "$disk" >/tmp/after
grow
sfdisk --dump "$disk" | cmp /tmp/after -
[[ $(blkid -p -s UUID -o value "${disk}p4") == "$uuid" ]]
[[ $(blockdev --getsz "${disk}p4") == $((8 * 1024 * 2048 - 3966 * 2048 - 33)) ]]
[[ $(df -B1 --output=size "$msd" | tail -1) -gt $((4 * 1024 ** 3)) ]]
grep -Fxq preserved "$msd/probe"
for dir in /mnt /mnt/boot /mnt/var/lib/kvmd/{pst,msd}; do
  findmnt --noheadings --mountpoint "$dir" -o OPTIONS | grep -E '^ro(,|$)'
done
# Check that neither SPL nor the FIT was changed by writing the GPT.
cmp -n $((16 * 1024 ** 2 - 32768)) /image /tmp/card 32768 32768
df -h /mnt /mnt/boot "$msd"
echo 'Verified MSD growth, repeat execution, data, UUID and read-only mounts'
