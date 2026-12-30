# PiKVM quick start

## 1. Download and flash

Download the artifact for your board from a successful [Build PiKVM](https://github.com/chainsx/pikvm-build/actions/workflows/build.yml) run and extract the ZIP, or [build your own image](README.md#build-an-image).

| Board | Artifact |
| --- | --- |
| Radxa ZERO 3E + LT6911C | `pikvm-zero3-image` |
| Firefly Station P2 + RK628D | `pikvm-station-p2-rk628d-image` |

**Flashing erases the entire card. Back up your settings and virtual media first.**

Run `sha256sum -c *-[0-9]*.img.xz.sha256` in the image directory. Once the checksum passes, decompress the `.img.xz` file and flash the resulting `.img` to a microSD card of at least 8 GB.

## 2. Connect and power on

1. With the board powered off, insert the card. On the ZERO 3E, connect the LT6911C to the CSI port with a ribbon cable.
2. Connect the target computer's HDMI output to the capture device's HDMI input. Use a USB data cable to connect the computer to the board's OTG port.
3. Connect the board to a trusted Ethernet network with DHCP, then power it on. Keep power connected while PiKVM generates keys and certificates and expands the `PIMSD` virtual media partition to fill the remaining space.

## 3. Sign in and change passwords

Find the board's IP address in your router's DHCP leases. Open `https://<board-ip>/` and sign in with `admin` / `admin`.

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
- **Boot issues** — Set the serial console to `1500000 8N1` with flow control off. On the ZERO 3E, set `verbosity=7` in `/boot/bootEnv.txt` for detailed logs. If the microSD card is unstable, add `sd_safe=1` to lower its speed.
