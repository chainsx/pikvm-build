from pathlib import Path

# Check the actual packed EDID descriptors installed as DKMS source. Shorter
# QHD blanking split frames in half despite correctly reporting 60 Hz.
source = next(Path('/usr/src').glob('lt6911c-*/lt6911c.c')).read_text()
assert '640, 3840, 480, 2160, 25000000, 267960000' in source
rates = [line.strip() for line in source.splitlines() if line.strip().startswith('LT_RB(')]
assert all(line.startswith('LT_RB(3840, ') for line in rates)
assert sorted(int(line.split(', ')[2]) for line in rates) == [15, 20, 24, 24, 25, 30, 30]
assert sum('V4L2_DV_FL_REDUCED_FPS' in line for line in rates) == 2
# The RK3566 BSP can enter a permanent skip loop: DMA advances, but no
# buffers reach userspace. Synchronize the CSI parser, not the skip count.
skip = source.split('case RKMODULE_GET_SKIP_FRAME:')[1].split('return 0;')[0]
assert '*(u32 *)arg = 0;' in skip
for name, expected in [('qhd', (2560, 1440, 320, 60, 60)), ('uhd', (3840, 2160, 220, 40, 30))]:
    body = source.split(f'static const u8 {name}[] = {{')[1].split('}')[0]
    data = bytes(int(x, 16) for x in body.split(','))
    assert len(data) == 18
    w, h = data[2] + ((data[4] >> 4) << 8), data[5] + ((data[7] >> 4) << 8)
    x, y = data[3] + ((data[4] & 15) << 8), data[6] + ((data[7] & 15) << 8)
    rate = int.from_bytes(data[:2], 'little') * 10000 / ((w + x) * (h + y))
    assert (w, h, x, y, rate) == expected
print('Verified LT6911C EDID timings')
