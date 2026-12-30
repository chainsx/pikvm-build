# PiKVM Build

为 Rockchip 开发板构建 Arch Linux ARM 版 PiKVM 镜像，使用 Rockchip MPP 硬件编码。
基于 [pikvm/os](https://github.com/pikvm/os) 和 [pi-builder](https://github.com/mdevaev/pi-builder)。

[下载镜像](https://github.com/chainsx/pikvm-build/actions/workflows/build.yml) · [烧录与登录](QUICKSTART.md) · [添加板卡](boards/README.md) · [源码与版本](vendor/README.md)

| 板卡 | HDMI 采集 | 内核 | `BOARD` |
| --- | --- | --- | --- |
| Radxa ZERO 3E（RK3566） | LT6911C | 6.1 | `zero3`（默认） |
| Firefly Station P2（RK3568） | RK628D | 5.10 | `station-p2-rk628d` |

## 构建镜像

使用原生 ARM64 Linux，安装 Docker、Git、GNU Make、Bash、Python 3.10+、curl、gzip、xz 和 coreutils。
Docker 需要能运行特权容器并访问 loop 设备。

```sh
git clone https://github.com/chainsx/pikvm-build.git
cd pikvm-build
export BOARD=zero3  # Station P2 使用 station-p2-rk628d
make image IMAGE_XZ=1 TEST_BOOT=1 TEST_GROW=1
make verify
```

镜像和 SHA-256 校验文件位于 `images/v2-hdmi-<BOARD>/aarch64/`。
两块板共享构建缓存，使用 `make -f build_all.mk` 依次构建。

## 常用命令

| 命令 | 用途 |
| --- | --- |
| `make versions` | 查看软件包版本和源码提交 |
| `make check-repository check-locks` | 检查仓库和依赖锁 |
| `make firmware` | 重新编译内核和 U-Boot |
| `make packages` | 构建软件包并输出到 `build/packages/` |

本地配置可从 [config.example.mk](config.example.mk) 复制到 `config.mk`。构建清单位于 `build/manifest/`。
