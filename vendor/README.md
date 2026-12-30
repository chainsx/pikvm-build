# 源码与版本

[config/versions.env](../config/versions.env) 固定源码提交、归档摘要和包版本。使用 `make versions` 查看当前板卡的版本。

## 固件仓库

| 板卡 | 源码 | 提交变量 |
| --- | --- | --- |
| ZERO 3E | [linux-rockchip · pikvm-rk-6.1-rkr7.2](https://github.com/chainsx/linux-rockchip/tree/pikvm-rk-6.1-rkr7.2) | `KERNEL_REF` |
| ZERO 3E | [u-boot-rk356x · pikvm/v2025.10](https://github.com/chainsx/u-boot-rk356x/tree/pikvm/v2025.10) | `UBOOT_REF` |
| Station P2 | [kernel-firefly-rk356x-vendor](https://github.com/chainsx/kernel-firefly-rk356x-vendor) | `FIREFLY_KERNEL_REF` |
| Station P2 | [u-boot-firefly-rk356x-vendor](https://github.com/chainsx/u-boot-firefly-rk356x-vendor) | `FIREFLY_UBOOT_REF` |
| 共用 | [rockchip-linux/rkbin](https://github.com/rockchip-linux/rkbin) | `RKBIN_REF` |

ZERO 3E 的板级改动直接提交到内核和 U-Boot 仓库，推送后更新对应的完整提交号。
`build/sources/` 由构建脚本管理，请在独立工作树开发。

## 归档与更新

| 目录 | 内容 |
| --- | --- |
| `sources/` | LT6911C、MPP、v4l-utils、libv4l-rkmpp 和 uStreamer 的原始发布归档 |
| `build/` | pi-builder 和 linux-profile 源码快照 |
| `pikvm/` | kvmd、Janus 和 uStreamer 的官方包及签名 |
| `firmware/` | [Station P2 早期设备树和 AP6275S 固件](https://github.com/chainsx/build/tree/1de0add3112ca869cb5b23cf4c6cfd409f183285/packages/blobs)，由 [blobs.sha256](../boards/station-p2-rk628d/blobs.sha256) 校验 |

1. 更新版本和摘要。若更换 `sources/` 的发布归档，在仓库根目录执行 `scripts/fetch-tags.sh --vendor-update`。
2. 同版本改动递增 `*_PKGREL`，版本升级时重置为 1。精确依赖变化时同步递增依赖方的发行号。
3. 运行 `make update-local-lock` 更新本板已有自建包的版本，再运行 `make check-locks`。整体升级系统依赖时使用 `make update-lock`，提交前检查 `git diff -- config/ boards/`。
