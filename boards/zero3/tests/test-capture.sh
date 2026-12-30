#!/usr/bin/env bash
# On-board only. Close all stream clients and keep the HDMI mode fixed.
# Stream bytes through a pipe, never store the captured video on the card.
set -Eeuo pipefail
export LC_ALL=C
rounds=${1:-3}
[[ $rounds =~ ^[1-9][0-9]?$ ]] || { echo 'Expected 1..99 rounds' >&2; exit 2; }
if pgrep -f '^kvmd/streamer' >/dev/null; then
  echo 'Close KVM viewers and wait for uStreamer to exit first.' >&2
  exit 1
fi
ctl() { timeout 6 v4l2-ctl -d /dev/kvmd-video "$@"; }
timing=$(ctl --query-dv-timings)
width=$(awk '/Active width:/ {print $3}' <<<"$timing")
height=$(awk '/Active height:/ {print $3}' <<<"$timing")
[[ $width =~ ^[1-9][0-9]+$ && $height =~ ^[1-9][0-9]+$ ]]
cursor=$(journalctl -kb -n1 --show-cursor --no-pager | sed -n 's/^-- cursor: //p')
[[ -n $cursor ]]
for ((i=1; i<=rounds; ++i)); do
  ctl --set-dv-bt-timings=query --set-fmt-video="width=$width,height=$height,pixelformat=YUYV"
  # DMA activity alone is not enough: verify five frames reached userspace.
  size=$(ctl --stream-mmap=5 --stream-count=5 --silent --stream-to=- | wc -c)
  if ((size != width * height * 2 * 5)); then
    echo "Unexpected capture size: $size bytes at ${width}x${height}" >&2
    exit 1
  fi
done
journalctl --sync
log=$(journalctl -kb --after-cursor="$cursor" --no-pager)
if grep -Ei 'MIPI_CSI2 ERR|No CSI blanking|multi[_ ]?fs|HDMI signal lost|Page fault at|fifo overflow|bandwidth lack|dummy buffer too small' <<<"$log"; then
  echo 'Capture or signal error; inspect the kernel journal.' >&2
  exit 1
fi
# In this single-channel test, each stop must release the shared DMA
# fallback. A mapping from the preceding smaller mode is unsafe at 4K.
mapfile -t sizes < <(sed -n 's/.*rkcif_mipi_lvds: Allocate dummy buffer, size: \(0x[0-9a-fA-F]*\)$/\1/p' <<<"$log")
if ((${#sizes[@]} != rounds)); then
  echo "Expected $rounds DMA allocations, found ${#sizes[@]}" >&2
  exit 1
fi
for size in "${sizes[@]}"; do
  if ((size < width * height * 2)); then
    echo "Undersized DMA mapping: $size at ${width}x${height}" >&2
    exit 1
  fi
done
echo "Verified $rounds starts and $((5 * rounds)) YUYV frames at ${width}x${height}"
