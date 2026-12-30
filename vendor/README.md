# Sources and versions

[config/versions.env](../config/versions.env) pins source commits, archive checksums and package versions. Run `make versions` to see the versions for the selected board.

## Firmware repositories

| Board | Source | Commit variable |
| --- | --- | --- |
| ZERO 3E | [linux-rockchip · pikvm-rk-6.1-rkr7.2](https://github.com/chainsx/linux-rockchip/tree/pikvm-rk-6.1-rkr7.2) | `KERNEL_REF` |
| ZERO 3E | [u-boot-rk356x · pikvm/v2025.10](https://github.com/chainsx/u-boot-rk356x/tree/pikvm/v2025.10) | `UBOOT_REF` |
| Station P2 | [kernel-firefly-rk356x-vendor · pikvm/station-p2-5.10](https://github.com/chainsx/kernel-firefly-rk356x-vendor/tree/pikvm/station-p2-5.10) | `FIREFLY_KERNEL_REF` |
| Station P2 | [u-boot-firefly-rk356x-vendor · pikvm/station-p2-2017.09](https://github.com/chainsx/u-boot-firefly-rk356x-vendor/tree/pikvm/station-p2-2017.09) | `FIREFLY_UBOOT_REF` |
| Both | [rockchip-linux/rkbin](https://github.com/rockchip-linux/rkbin) | `RKBIN_REF` |

Push firmware changes to the corresponding kernel or U-Boot repository, then update the full commit IDs here.
The two boards pin U-Boot independently. Keep kernel and U-Boot changes in those repositories, not as build-time patches.
Use a separate worktree for development. The build scripts manage `build/sources/`.

## Archives and updates

| Directory | Contents |
| --- | --- |
| `sources/` | Upstream release archives for LT6911C, MPP, v4l-utils, libv4l-rkmpp and uStreamer |
| `build/` | Source snapshots of pi-builder and linux-profile |
| `arch/<repo>/` | Locked Arch Linux ARM packages removed from rolling mirrors, with their original `.sig` files |
| `pikvm/` | Official kvmd, Janus and uStreamer packages and signatures |
| `firmware/` | [Station P2 early boot device tree and AP6275S firmware](https://github.com/chainsx/build/tree/1de0add3112ca869cb5b23cf4c6cfd409f183285/packages/blobs), verified against [blobs.sha256](../boards/station-p2-rk628d/blobs.sha256) |

1. Update versions and checksums. To refresh release archives in `sources/`, run `scripts/fetch-tags.sh --vendor-update` from the repository root.
2. Increment `*_PKGREL` for changes within a version. Reset it to 1 for a new version. Increment the release number of any package whose exact dependency version changes.
3. Run `make update-local-lock` to refresh existing local package versions for the selected board, then run `make check-locks`. Use `make update-lock` for a full system dependency update. Review `git diff -- config/ boards/` before committing.
