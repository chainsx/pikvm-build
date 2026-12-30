#!/usr/bin/env bash
# On-board only: read the same regions of the boot medium without writes,
# cache flushing, clock changes, or assumptions about Linux MMC numbering.
set -Eeuo pipefail
export LC_ALL=C
partition=$(realpath "/sys/dev/block/$(findmnt -rn -o MAJ:MIN /)")
[[ -r $partition/partition ]]
disk=$(dirname "$partition")
name=${disk##*/}
[[ $name =~ ^mmcblk[0-9]+$ && -b /dev/$name ]]
card=$(realpath "$disk/device")
host=$(basename "$(dirname "$card")")
[[ $host =~ ^mmc[0-9]+$ ]]
printf '%s: %s %s (%s)\n' "$name" "$(<"$card/type")" "$(<"$card/name")" "$host"
cat "/sys/kernel/debug/$host/ios"
(( $(<"$disk/size") >= 896 * 2048 ))
for offset in 256 512 768; do
  dd if="/dev/$name" of=/dev/null bs=1M iflag=direct skip="$offset" count=128
done
