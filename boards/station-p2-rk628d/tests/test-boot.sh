#!/usr/bin/env bash
# Check the Station P2 SPL and FITs, then exercise boot.scr in sandbox. No host disk or hardware access.
set -Eeuo pipefail
cd "$(mktemp -d)"
if [[ $# == 0 ]]; then
  dd if=/image of=loader bs=512 skip=64 count=$((32768-64)) status=none
  dd if=/image of=boot.fat bs=1M skip=16 count=256 status=none
  LC_ALL=C fsck.fat -nl boot.fat | tee files
  for file in boot.cmd boot.scr bootEnv.txt Image rk-kernel.dtb; do
    grep -Fq "Checking file /$file " files
  done
  # A resident distro boot scans extlinux before boot.scr.
  if grep -Fiq 'Checking file /extlinux/extlinux.conf ' files; then exit 1; fi
  grep -aFq 'part uuid ${devtype} ${devnum}:3 rootuuid || exit 1' boot.fat
  grep -aFq 'root=PARTUUID=${rootuuid} ro rootwait rootfstype=ext4' boot.fat
  read -r start uuid < <(partx --raw --noheadings --nr 3 -o START,UUID /image)
  [[ $start =~ ^[0-9]+$ && -n $uuid ]]
  [[ $(blkid -p -O "$((start * 512))" -s LABEL -o value /image) == PIROOT ]]
  [[ $(blkid -p -O "$((start * 512))" -s TYPE -o value /image) == ext4 ]]
  echo "Verified boot files and GPT partition 3 (PIROOT, PARTUUID=$uuid)"
else
  cp "$1" loader
fi
# Binman includes a filename only in the primary FIT header. Validate both
# independent tables and compare their payloads, not slot padding or headers.
python3 -I - <<'PY'
import hashlib
from pathlib import Path
import subprocess

loader = Path('loader').read_bytes()
base, slot = 8 * 1024**2 - 64 * 512, 4 * 1024**2
assert loader.startswith(b'RKNS')
assert hashlib.sha256(loader[:1536]).digest() == loader[1536:1568], 'RKNS header'
end = 2048
for i, name in enumerate(['DDR', 'SPL']):
    entry = 0x78 + i * 88
    off = int.from_bytes(loader[entry:entry+2], 'little') * 512
    size = int.from_bytes(loader[entry+2:entry+4], 'little') * 512
    assert off == end and size and off + size <= base, name
    end = off + size
    assert hashlib.sha256(loader[off:end]).digest() == loader[entry+24:entry+56], name
    if name == 'SPL':
        assert b'U-Boot SPL 2025.10-pikvm' in loader[off:end]
        assert b'SPL: trying backup MMC FIT' in loader[off:end]
        assert b'u-boot,spl-boot-device' in loader[off:end]

def prop(node, key, fmt='s'):
    return subprocess.check_output(['fdtget', '-t', fmt, 'fit', node, key], text=True).strip()

def check_fit(fit):
    assert fit[:4] == bytes.fromhex('d00dfeed')
    Path('fit').write_bytes(fit)
    conf = '/configurations/' + prop('/configurations', 'default')
    assert prop(conf, 'firmware') == 'atf-1' and prop(conf, 'fdt') == 'fdt-1'
    assert prop(conf, 'description') == 'rockchip/rk3568-roc-pc.dtb'
    loadables = prop(conf, 'loadables').split()
    assert loadables == ['u-boot', 'optee', 'atf-2', 'atf-3', 'atf-4', 'atf-5', 'atf-6']
    for name, addr in [('atf-1', 0x40000), ('u-boot', 0xa00000), ('optee', 0x8400000)]:
        for key in ['load', 'entry']:
            assert int(prop('/images/' + name, key, 'u')) == addr
    start = int.from_bytes(fit[4:8], 'big')
    assert start % 512 == 0
    images = {}
    for name in ['atf-1', 'fdt-1', *loadables]:
        node = '/images/' + name
        off = start + int(prop(node, 'data-offset', 'u'))
        length = int(prop(node, 'data-size', 'u'))
        assert off % 512 == 0 and length and off + length <= len(fit), name
        data = fit[off:off+length]
        assert prop(node + '/hash', 'algo') == 'sha256'
        digest = bytes(map(int, prop(node + '/hash', 'value', 'bu').split()))
        assert hashlib.sha256(data).digest() == digest, name
        images[name] = data
    return images

images = check_fit(loader[base:base+slot])
assert images == check_fit(loader[base+slot:base+2*slot])
Path('control.dtb').write_bytes(images['fdt-1'])
Path('uboot').write_bytes(images['u-boot'])
assert b'bootdelay=2\0' in images['u-boot']
assert b'scriptaddr=0x00c00000\0' in images['u-boot']
print('Verified DDR, SPL and both FITs including BL31/BL32, U-Boot and control FDT')
PY
[[ $(fdtget control.dtb /aliases mmc0) == /mmc@fe310000 ]]
[[ $(fdtget control.dtb /aliases mmc1) == /mmc@fe2b0000 ]]
strings uboot >loader.env
cmd=$(sed -n 's/^bootcmd=//p' loader.env)
[[ $cmd == *'fdt get value bootdev /chosen u-boot,spl-boot-device'* ]]
[[ $cmd == *'load ${devtype} ${devnum}:${distro_bootpart} ${scriptaddr} boot.scr; then source ${scriptaddr}'* ]]
if [[ $# != 0 ]]; then exit 0; fi

# stdin contains the pinned source. Only the storage backend and the location
# of the SPL-supplied control DT change. Keep the real ARM64 Image checks.
[[ -f /.dockerenv && -f /image ]]
mkdir sandbox
tar -xf - -C sandbox
cd sandbox
sed -i '/^int booti_setup(/,$d' arch/sandbox/lib/bootm.c
echo '#include "../../arm/lib/image.c"' >> arch/sandbox/lib/bootm.c
make -s sandbox_defconfig
scripts/config --set-val SANDBOX_RAM_SIZE_MB 1024 -d SANDBOX_SDL -d VIDEO_SANDBOX_SDL \
  -d UNIT_TEST -d UPL -d CMD_UPL -d EFI_LOADER -d LTO -e LEGACY_IMAGE_FORMAT -e FIREFLY_LEGACY_SCRIPT
make -s olddefconfig
make -s -j"$(nproc)" u-boot u-boot.dtb

cmd=${cmd/'setenv devtype mmc'/'setenv devtype host'}
cmd=${cmd/'fdt addr ${fdtcontroladdr}'/'fdt addr 0x01000000'}
truncate -s 1M unused.img
checks='fdt print /chosen bootargs; fdt print /i2c@fe5d0000/rk628_csi_v4l2@50 compatible &&
  fdt print /rkcif_mipi_lvds pikvm,rk628 && fdt print /dwmmc@fe2b0000 sd-uhs-sdr104 &&
  echo P2-DT-OK'
trap 'cat boot.log' ERR
for dev in 0 1; do
  fdtput -t s ../control.dtb /chosen u-boot,spl-boot-device "$(fdtget ../control.dtb /aliases mmc$dev)"
  # Sandbox numbers block devices in binding order, not by their label.
  media=(unused.img unused.img)
  media[dev]=/image
  timeout 30 ./u-boot -d u-boot.dtb -c "host bind 0 ${media[0]}; host bind 1 ${media[1]}; \
    host load hostfs - 0x01000000 ../control.dtb; setenv scriptaddr 0x00c00000; \
    $cmd; ${checks//$'\n'/ }" >boot.log 2>&1
  grep -Fq "PiKVM: Station P2 boot script on host $dev:1" boot.log
  grep -Fq 'Importing Station P2 boot environment' boot.log
  grep -Fq '## Transferring control to Linux (at address 02000000)' boot.log
  grep -Fq "root=PARTUUID=$uuid ro rootwait rootfstype=ext4" boot.log
  grep -Fq 'console=tty1 console=ttyS2,1500000n8' boot.log
  grep -Fq 'rockchip,rk628-csi-v4l2' boot.log
  grep -Fq 'P2-DT-OK' boot.log
  echo "Verified mmc$dev boot.scr, Image, RK628, SDR104 and root PARTUUID=$uuid in sandbox"
done
# Even with a bootable image present on both devices, never guess the disk.
fdtput -t s ../control.dtb /chosen u-boot,spl-boot-device /unknown
timeout 30 ./u-boot -d u-boot.dtb -c "host bind 0 /image; host bind 1 /image; \
  host load hostfs - 0x01000000 ../control.dtb; setenv scriptaddr 0x00c00000; \
  setenv devnum 1; $cmd" >boot.log 2>&1
grep -Fq 'PiKVM: boot failed' boot.log
if grep -Fq 'PiKVM: Station P2 boot script' boot.log; then exit 1; fi
