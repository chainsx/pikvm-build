#!/usr/bin/env bash
# Validate the vendor SPL/FIT layout offline. No host disk or hardware access.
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
# Vendor mkimage may exit successfully even when BL31 extraction failed.
python3 -I - <<'PY'
import hashlib
from pathlib import Path
import subprocess

loader = Path('loader').read_bytes()
base, slot = 8 * 1024**2 - 64 * 512, 4 * 1024**2
assert loader.startswith(b'RKNS')
assert hashlib.sha256(loader[:1536]).digest() == loader[1536:1568], 'RKNS header'
# RK3568 IDB entries store the start and length in sectors, followed by a hash.
end = 2048
for i, name in enumerate(['DDR', 'SPL']):
    entry = 0x78 + i * 88
    off = int.from_bytes(loader[entry:entry+2], 'little') * 512
    size = int.from_bytes(loader[entry+2:entry+4], 'little') * 512
    assert off == end and size and off + size <= base, name
    end = off + size
    assert hashlib.sha256(loader[off:end]).digest() == loader[entry+24:entry+56], name
    if name == 'SPL':
        assert b'U-Boot SPL 2017.09' in loader[off:end]
fit = loader[base:base+slot]
assert fit[:4] == bytes.fromhex('d00dfeed') and fit == loader[base+slot:base+2*slot]
Path('fit').write_bytes(fit)

def prop(node, key, fmt='s'):
    return subprocess.check_output(['fdtget', '-t', fmt, 'fit', node, key], text=True).strip()

conf = '/configurations/' + prop('/configurations', 'default')
assert prop(conf, 'firmware') == 'atf-1' and prop(conf, 'fdt') == 'fdt'
loadables = prop(conf, 'loadables').split()
assert loadables == ['uboot', 'atf-2', 'atf-3', 'atf-4', 'atf-5', 'atf-6', 'optee']
for name, addr in [('atf-1', 0x40000), ('uboot', 0xa00000), ('optee', 0x8400000)]:
    assert int(prop('/images/' + name, 'load', 'u')) == addr, name
# The vendor SPL aligns external payloads to a whole SD sector.
start = (int.from_bytes(fit[4:8], 'big') + 511) & ~511
for name in ['atf-1', 'fdt', *loadables]:
    node = '/images/' + name
    off = start + int(prop(node, 'data-offset', 'u'))
    length = int(prop(node, 'data-size', 'u'))
    assert off % 512 == 0 and length and off + length <= slot, name
    data = fit[off:off+length]
    assert prop(node + '/hash', 'algo') == 'sha256'
    digest = bytes(map(int, prop(node + '/hash', 'value', 'bu').split()))
    assert hashlib.sha256(data).digest() == digest, name
    if name == 'fdt':
        Path('control.dtb').write_bytes(data)
        assert subprocess.check_output(['fdtget', 'control.dtb', '/aliases', 'mmc0'],
                                       text=True).strip() == '/sdhci@fe310000'
        assert subprocess.check_output(['fdtget', 'control.dtb', '/aliases', 'mmc1'],
                                       text=True).strip() == '/dwmmc@fe2b0000'
    if name == 'uboot':
        assert b'U-Boot 2017.09(' in data
        assert b'bootdelay=2\0' in data
        assert b'kernel_addr_r=0x02000000\0' in data
        assert b'scriptaddr=0x00c00000\0' in data
        assert b'fdt_addr_r=0x08300000\0' in data
        assert (b'bootcmd=setenv distro_bootpart 1 && '
                b'load ${devtype} ${devnum}:${distro_bootpart} ${scriptaddr} boot.scr && '
                b'source ${scriptaddr}\0') in data
print('Verified DDR, SPL, redundant FITs, BL31/BL32, U-Boot, control FDT and boot.scr bootcmd')
PY
