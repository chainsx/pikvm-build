# PiKVM quick start

## 1. Download and flash

Download your board's image and matching `.sha256` file from the [latest release](https://github.com/chainsx/pikvm-build/releases/latest), or [build your own image](README.md#build-an-image).

| Board | Image |
| --- | --- |
| Radxa ZERO 3E + LT6911C | `v2-hdmi-zero3-aarch64-YYYYMMDD.img.xz` |
| Firefly Station P2 + RK628D | `v2-hdmi-station-p2-rk628d-aarch64-YYYYMMDD.img.xz` |

**Flashing erases the entire card. Back up your settings and virtual media first.**

Run `sha256sum -c *-[0-9]*.img.xz.sha256` in the image directory. Once the checksum passes, decompress the `.img.xz` file and flash the resulting `.img` to a microSD card of at least 8 GB.

## 2. Connect and power on

1. With the board powered off, insert the card. On the ZERO 3E, connect the LT6911C to the CSI port with a ribbon cable.
2. Connect the target computer's HDMI output to the capture device's HDMI input. Use a USB data cable to connect the computer to the board's OTG port.
3. Connect the board to a trusted Ethernet network with DHCP, then power it on. Keep power connected while PiKVM generates keys and certificates and expands the `PIMSD` virtual media partition to fill the remaining space.

## 3. Sign in and change passwords

Find the board's IP address in your router's DHCP leases. On the Station P2, either Ethernet port can obtain a DHCP lease. If both provide an IPv4 default route, `eth0` takes priority over `eth1`.

Open `https://<board-ip>/` and sign in with `admin` / `admin`.

Connect over SSH with `root` / `root`. Run these commands to change the system and web passwords, then restore read-only mode.

```sh
rw
passwd
kvmd-htpasswd set admin
ro
```

IPMI has a separate password. Change its default credentials of `admin` / `admin` before enabling it.

## Troubleshooting

- **No video** — Check the HDMI connection, set the target computer to 1080p60 and wait for the signal to lock. Use Ethernet and WebRTC for low latency.
- **Station P2 capture** — With the KVM page open, run `v4l2-ctl -d /dev/kvmd-video --query-dv-timings` over SSH. This checks the live HDMI input; `--get-dv-timings` can show a cached mode after signal loss.
- **Station P2 black screen** — If the live query reports `No locks available` and 0 Hz, check the source and HDMI cable before restarting the web service. Reading the EDID does not prove that the source is sending video. If the source reports a connected display but its display driver logs a timeout, temporarily switch to another supported refresh rate and back. The receiver retries clock detection without forcing a display disconnect.
- **Station P2 colours** — To check the capture path, close all KVM viewers and wait for uStreamer to exit. Run [pattern.py](tools/latency/pattern.py) on the HDMI source with full-range RGB output and [test-capture.py](boards/station-p2-rk628d/tests/test-capture.py) on the P2 while the pattern is visible. It checks packed YUYV and neutral greys without saving frames.
- **Station P2 SD speed** — Check `journalctl -kb | grep -E 'fe2b0000.dwmmc|SDXC|SDHC|tuning execution'`. A compatible UHS-I card should tune on the SD controller (`fe2b0000`); successful tuning on the Wi-Fi controller alone does not verify the SD card.
- **Station P2 keyboard, mouse or virtual media missing** — Check `systemctl status kvmd-otg` and `cat /sys/class/udc/*/state`. With the target awake and connected, expect `configured`. An active service alone does not confirm USB enumeration.
- **Boot issues** — Set the serial console to `1500000 8N1` with flow control off.
- **Station P2** — Look for `PiKVM: Station P2 boot script` and a non-empty `root=PARTUUID=` in the serial log. The script reads partition 3 on the boot device (SD or eMMC). After cloning to eMMC, remove the identical SD card before booting to avoid duplicate partition IDs.
- **Station P2 boot settings** — Edit `bootEnv.txt` on the first partition. Use the supplied `boot.scr`: it works with both the PiKVM 2025.10 loader and resident Firefly 2017.09 loaders. For compatibility, regenerate it with the Station P2 build of `mkimage`, not a generic copy. If a resident U-Boot finds an old `extlinux/extlinux.conf` first, back up and rename that file so it can find `boot.scr`.
- **ZERO 3E** — Set `verbosity=7` in `/boot/bootEnv.txt` for detailed logs. If the microSD card is unstable, add `sd_safe=1` to lower its speed.
