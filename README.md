# PiKVM Build

Build Arch Linux ARM images for Rockchip boards with Rockchip MPP hardware video encoding.
Based on [pikvm/os](https://github.com/pikvm/os) and [pi-builder](https://github.com/mdevaev/pi-builder).

[Download images](https://github.com/chainsx/pikvm-build/actions/workflows/build.yml) · [Quick start](QUICKSTART.md) · [Add a board](boards/README.md) · [Sources and versions](vendor/README.md)

| Board | HDMI capture | Kernel | `BOARD` |
| --- | --- | --- | --- |
| Radxa ZERO 3E (RK3566) | LT6911C | 6.1 | `zero3` (default) |
| Firefly Station P2 (RK3568) | RK628D | 5.10 | `station-p2-rk628d` |

## Build an image

Use a native ARM64 Linux host with Docker, Git, GNU Make, Bash, Python 3.10+, curl, gzip, xz and coreutils.
Docker must be able to run privileged containers and access loop devices.

```sh
git clone https://github.com/chainsx/pikvm-build.git
cd pikvm-build
export BOARD=zero3  # For Station P2, use station-p2-rk628d
make image IMAGE_XZ=1 TEST_BOOT=1 TEST_GROW=1
make verify
```

Find the image and SHA-256 checksum in `images/v2-hdmi-<BOARD>/aarch64/`.
Both boards share a build cache. Use `make -f build_all.mk` to build them sequentially.

## Common commands

| Command | Purpose |
| --- | --- |
| `make versions` | Show package versions and source revisions |
| `make check-repository check-locks` | Check the repository and dependency locks |
| `make firmware` | Rebuild the kernel and U-Boot |
| `make packages` | Build packages in `build/packages/` |

Copy [config.example.mk](config.example.mk) to `config.mk` for local settings. Build manifests are in `build/manifest/`.
