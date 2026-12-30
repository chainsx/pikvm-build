#!/usr/bin/env python3
"""On the P2, with viewers closed and tools/latency/pattern.py on the HDMI host.

Use RGB full-range output, no night light, and a fixed progressive mode.
Only inspect the six reference patches; never write video to the SD card.
"""
import re
import statistics
import subprocess


def ctl(*args):
    return subprocess.check_output(
        ['v4l2-ctl', '-d', '/dev/kvmd-video', *args], timeout=8,
    )


def check_patches(frame, width, height):
    if len(frame) != 2 * width * height:
        raise SystemExit(f'Unexpected packed frame size: {len(frame)}')
    # Y0 Cb Y1 Cr, full-range BT.601. Also catch a non-D65 EDID white point.
    patches = {
        'black': (0, 128, 128), 'white': (255, 128, 128),
        'red': (76, 85, 255), 'green': (150, 44, 21),
        'blue': (29, 255, 107), 'grey': (128, 128, 128),
    }
    for i, (name, (y, cb, cr)) in enumerate(patches.items()):
        # Use a strip inside each patch to tolerate a cursor and dithering.
        row = 2 * (height * 9 // 10) * width
        left = (4 * i + 1) * width // 32
        right = (4 * i + 3) * width // 32
        strip = frame[row + 2 * (left & ~1):row + 2 * (right & ~1)]
        actual = tuple(statistics.median(strip[j::4]) for j in range(4))
        expected = (y, cb, y, cr)
        if any(abs(a - b) > 5 for a, b in zip(actual, expected)):
            raise SystemExit(f'{name}: expected YUYV near {expected}, got {actual}')


def main():
    timing = ctl('--query-dv-timings').decode()
    width = int(re.search(r'Active width:\s+(\d+)', timing)[1])
    height = int(re.search(r'Active height:\s+(\d+)', timing)[1])
    for _ in range(3):
        fmt = ctl('--set-dv-bt-timings=query',
                  f'--set-fmt-video=width={width},height={height},pixelformat=YUYV',
                  '--get-fmt-video').decode()
        pitch = re.search(r'Bytes per Line\s*:\s*(\d+)', fmt)
        if "'YUYV'" not in fmt or not pitch or int(pitch[1]) != 2 * width:
            raise SystemExit(f'Incorrect packed format:\n{fmt}')
        frame = ctl('--stream-mmap=5', '--stream-skip=3', '--stream-count=1',
                    '--silent', '--stream-to=-')
        check_patches(frame, width, height)
    print(f'Verified 3 starts, pitch and RGB patches at {width}x{height}')


if __name__ == '__main__':
    main()
