#!/usr/bin/env bash
# Run inside the offline firmware container. stdin is the pinned U-Boot source
# archive. Never execute the image's kernel or give the sandbox a real disk.
set -Eeuo pipefail
export LC_ALL=C
[[ -f /.dockerenv && -f /image ]]
cd "$(mktemp -d)"
tar -xf -

# Use U-Boot's ARM64 Linux Image header/relocation checks instead of sandbox's
# unsupported booti_setup stub. The final CPU handoff stays simulated.
sed -i '/^int booti_setup(/,$d' arch/sandbox/lib/bootm.c
echo '#include "../../arm/lib/image.c"' >> arch/sandbox/lib/bootm.c
make -s sandbox_defconfig
scripts/config --set-val SANDBOX_RAM_SIZE_MB 1024 -d SANDBOX_SDL -d VIDEO_SANDBOX_SDL \
  -d UNIT_TEST -d UPL -d CMD_UPL -d EFI_LOADER -d LTO -e CMD_UNLZ4 -e LZ4
make -s olddefconfig
make -s -j"$(nproc)" u-boot u-boot.dtb

# Extract the actual environment embedded before PIBOOT. Replace only the
# storage backend: host device 1 is the read-only SD image, not an MMC driver.
dd if=/image bs=1M count=16 status=none | strings >loader.env
cmd=$(sed -n 's/^bootcmd=//p' loader.env)
[[ $cmd == 'echo PiKVM:'* && $cmd == *'load mmc 1:1 ${scriptaddr} boot.scr'* ]]
addrs=$(sed -nE 's/^(scriptaddr|kernel_addr_r|fdt_addr_r|ramdisk_addr_r)=(0x[0-9a-f]+)$/setenv \1 \2;/p' loader.env | tr '\n' ' ')
truncate -s 1M unused.img
trap 'cat boot.log' ERR
checks='fdt print /chosen bootargs; fdt print /i2c@fe5b0000/lt6911c@2b compatible;
  fdt get value uart /serial@fe660000 status; fdt get value fiq /fiq-debugger status;
  fdt get value cif /rkcif_mipi_lvds status; fdt print /rkcif_mipi_lvds pikvm,lt6911c &&
  fdt print /mipi-csi2 pikvm,continuous-csi &&
  fdt print /mmc@fe2b0000 sd-uhs-sdr104 &&
  fdt print /mmc@fe2b0000 pikvm,sd-io-domain &&
  fdt print /mmc@fe2b0000 max-frequency &&
  fdt get value width /mmc@fe310000 bus-width &&
  fdt get value freq /mmc@fe310000 max-frequency &&
  echo EMMC=${width}:${freq} &&
  echo UART2=${uart} FIQ=${fiq} RKCIF=${cif}'
timeout 30 ./u-boot -d u-boot.dtb -c "host bind 0 unused.img; host bind 1 /image; $addrs ${cmd//mmc/host}; ${checks//$'\n'/ }" >boot.log 2>&1
# The sandbox returns from booti, unlike real hardware. Check the handoff
# marker and the *resulting* FDT rather than the boot command's exit code.
grep -Fq '## Transferring control to Linux (at address 02000000)' boot.log
grep -Fq 'lontium,lt6911c' boot.log
grep -Fq 'console=tty1 console=ttyS2,1500000n8' boot.log
grep -Fq 'Uncompressed size:' boot.log
grep -Fq 'loglevel=4' boot.log
grep -Eiq 'max-frequency.*0x0*8f0d180' boot.log
grep -Eiq 'EMMC=(0x)?0*8:(0x)?0*bebc200' boot.log
grep -Fq 'UART2=okay FIQ=disabled RKCIF=okay' boot.log
# Read partition 3's unique GUID independently of the U-Boot part command.
uuid=$(python3 - <<'PY'
import struct, uuid
with open('/image', 'rb') as image:
    image.seek(512 + 72)
    lba, _, size = struct.unpack('<QII', image.read(16))
    image.seek(lba * 512 + 2 * size + 16)
    print(uuid.UUID(bytes_le=image.read(16)))
PY
)
grep -Fq "root=PARTUUID=$uuid " boot.log
# Exercise the opt-in SD recovery mode in a fresh sandbox. Its property
# overrides must not change the separate eMMC clock.
safe='fdt print /mmc@fe2b0000 no-1-8-v && fdt print /mmc@fe2b0000 max-frequency &&
  fdt get value freq /mmc@fe310000 max-frequency && echo SAFE_EMMC=${freq}'
timeout 30 ./u-boot -d u-boot.dtb -c "host bind 0 unused.img; host bind 1 /image; $addrs setenv sd_safe 1; ${cmd//mmc/host}; ${safe//$'\n'/ }" >boot.log 2>&1
grep -Fq '## Transferring control to Linux (at address 02000000)' boot.log
grep -Eiq 'max-frequency.*0x0*2faf080' boot.log
grep -Eiq 'SAFE_EMMC=(0x)?0*bebc200' boot.log
echo "Verified boot.scr, ARM64 Image, ttyS2, LT6911C/RKCIF and root PARTUUID=$uuid in U-Boot sandbox"
