#!/usr/bin/env bash
# Validate the vendor SPL/FIT layout offline. No host disk or hardware access.
set -Eeuo pipefail
cd "$(mktemp -d)"
if [[ $# == 0 ]]; then
  dd if=/image of=loader bs=512 skip=64 count=$((32768-64)) status=none
  dd if=/image of=boot.fat bs=1M skip=16 count=256 status=none
  fsck.fat -n boot.fat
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
# The vendor SPL aligns external payloads to a whole SD sector.
start = (int.from_bytes(fit[4:8], 'big') + 511) & ~511
for name in ['atf-1', 'fdt', *loadables]:
    node = '/images/' + name
    off = start + int(prop(node, 'data-offset', 'u'))
    length = int(prop(node, 'data-size', 'u'))
    assert length and off + length <= slot, name
    data = fit[off:off+length]
    assert prop(node + '/hash', 'algo') == 'sha256'
    digest = bytes(map(int, prop(node + '/hash', 'value', 'bu').split()))
    assert hashlib.sha256(data).digest() == digest, name
    if name == 'fdt':
        Path('control.dtb').write_bytes(data)
        assert subprocess.check_output(['fdtget', 'control.dtb', '/aliases', 'mmc1'],
                                       text=True).strip() == '/dwmmc@fe2b0000'
    if name == 'uboot':
        assert b'bootdelay=2\0' in data
        assert b'kernel_addr_r=0x02000000\0' in data
        assert b'pxefile_addr_r=0x07000000\0' in data
        assert b'fdt_addr_r=0x08300000\0' in data
        assert (b'bootcmd=mmc dev 1 && part uuid mmc 1:3 rootuuid && '
                b'setenv devtype mmc && setenv devnum 1 && '
                b'setenv fdt_addr_r 0x08000000 && '
                b'echo PiKVM Station P2 SD root PARTUUID=${rootuuid} && '
                b'sysboot mmc 1:1 fat ${pxefile_addr_r} /extlinux/extlinux.conf\0') in data
print('Verified DDR, SPL, redundant FITs, BL31/BL32, U-Boot, control FDT and extlinux bootcmd')
PY
