# 构建输入与备份

本目录的归档直接存入 Git，不用 LFS。不要改包内代码；将改动作为补丁放在对应的
`packages/`，更新配方摘要和发行号。源码归档保留上游目录及许可文件，查看时可用
`tar -tzf vendor/sources/文件名`，或解压到独立临时目录。

- `sources/`：LT6911C、MPP、v4l-utils、libv4l-rkmpp、uStreamer 的原始 tag
  源码包。`scripts/fetch-tags.sh --list` 显示精确来源和 SHA-256。常规构建不访问
  这些上游；缺失或损坏时失败。升级时先审查并更新 `config/versions.env`，再显式运行
  `scripts/fetch-tags.sh --vendor-update` 联网按 tag 更新，核对后移除废弃版本。
- `build/`：固定提交的 [pi-builder](https://github.com/mdevaev/pi-builder.git)
  和 [linux-profile](https://github.com/mdevaev/linux-profile.git) 源码快照，均来自
  `master` 历史，不跟随分支。原生 ARM64 不使用 QEMU 静态二进制。更新时在对应的
  Git 仓库执行下面的命令，并更新文件名中的提交和 `versions.env` 中的摘要。
- `pikvm/`：与私有补丁和插件直接耦合的 **官方签名包**，不是三个上游的完整源码树。
  `kvmd` 的 Python/JS 补丁基于包内实际文件，Janus 插件用相同版本的头文件构建，
  系统 uStreamer 保留官方 Python 接口。升级时同步归档、`.sig` 及
  `config/arch-packages.lock`；即使本地有旧缓存，也不能代替缺失的入库文件。

```sh
# pi-builder
git archive --format=tar.gz "$PI_BUILDER_REF" -- ':!qemu/qemu-*' > "pi-builder-$PI_BUILDER_REF.tar.gz"
# linux-profile
git archive --format=tar.gz "$LINUX_PROFILE_REF" .bashrc .bash_profile .vimrc .vim > "linux-profile-$LINUX_PROFILE_REF.tar.gz"
```

## Station P2 RK628D

[参考仓库](https://github.com/chainsx/build/tree/1de0add3112ca869cb5b23cf4c6cfd409f183285) 的 `firefly-rk356x` 分支固定在 `FIREFLY_BUILD_REF`。
`firmware/<提交>/` 保留其 `packages/blobs/` 下的 `rk-kernel/rk-kernel.dtb` 和 `bcmdhd/ap6275s/` 原文件，
由 `boards/station-p2-rk628d/blobs.sha256` 校验，随内核包安装。固件遵循各自原许可，发布前需核对再分发权限。
内核配置基于 `config/kernel/linux-firefly-rk35xx-legacy.config`，保留 `patch/kernel/rk35xx-legacy/001-hid-sony.patch`。

两个厂商仓库没有对应 release tag。`platforms/firefly-rk35xx/platform.conf` 指定来源，构建只取以下完整提交，不拉分支最新内容：

| 仓库 | 参考分支 | 固定提交 |
| --- | --- | --- |
| [kernel-firefly-rk356x-vendor](https://github.com/chainsx/kernel-firefly-rk356x-vendor.git) | `5.10` | `e45c2a55514ae7f23e7af5ce4b10fcac94de5449` |
| [u-boot-firefly-rk356x-vendor](https://github.com/chainsx/u-boot-firefly-rk356x-vendor.git) | `main` | `696a969af92770f97cbdd83444c04f6edbe8f689` |

## ZERO 3 与共享固件仓库

源地址见 `platforms/rk35xx/platform.conf` 和 `platforms/rockchip/common.conf`。构建按
`config/versions.env` 中的完整提交检出源码。更新板级代码时先推送对应分支，再更新构建仓库的提交锁。

| 仓库 | 维护分支或来源 | 构建输入 |
|---|---|---|
| [linux-rockchip](https://github.com/chainsx/linux-rockchip/tree/pikvm-rk-6.1-rkr7.2) | `pikvm-rk-6.1-rkr7.2` | `KERNEL_REF`，含 ZERO 3 的 UART2、SD 和 HDMI 采集适配 |
| [u-boot-rk356x](https://github.com/chainsx/u-boot-rk356x/tree/pikvm/v2025.10) | `pikvm/v2025.10`，基于原始标签 [v2025.10](https://github.com/chainsx/u-boot-rk356x/tree/v2025.10) | `UBOOT_REF`，含以太网版控制设备树选择和 microSD 直启配置 |
| [rkbin](https://github.com/rockchip-linux/rkbin) | Rockchip 官方仓库，两块板共用 | `RKBIN_REF`，使用 `bin/rk35/` 下的固件和根目录的 `LICENSE` |

如需从镜像预置构建缓存，将下面三个环境变量设为实际镜像的 Git URL 或本地路径，在仓库根目录运行。
这些目录由构建脚本管理，切勿用作开发工作树。

```sh
source config/versions.env
scripts/checkout.sh "${KERNEL_MIRROR:?}" "$KERNEL_REF" build/sources/linux-rockchip
scripts/checkout.sh "${UBOOT_MIRROR:?}" "$UBOOT_REF" build/sources/u-boot-mainline
scripts/checkout.sh "${RKBIN_MIRROR:?}" "$RKBIN_REF" build/sources/rkbin
```

**以上不是整套系统的离线镜像。** 还应备份 Arch ARM 基础归档、其他锁定包和签名
（`build/downloads/arch/`）、Debian 工具链镜像与快照。锁能拒绝内容漂移，不能恢复
已经下架且没有备份的文件。发布镜像或第三方包前请核对上游许可和对应源码要求。
