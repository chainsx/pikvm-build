# PiKVM 快速上手

**Firefly Station P2 RK628D**：目前仅做构建验证。执行 `make image BOARD=station-p2-rk628d IMAGE_XZ=1 TEST_BOOT=1 TEST_GROW=1`，镜像在 `images/v2-hdmi-station-p2-rk628d/aarch64/`。详见[板卡说明](README.md#station-p2-rk628d待上板)。

以下接线、启动和性能数据仅适用于 **Radxa ZERO 3**。

准备 Radxa ZERO 3、LT6911C 四通道 HDMI 转 CSI-2 采集卡、**8 GB 或更大的 microSD 卡**、网线和 USB 数据线。镜像已包含采集驱动和 RKMPP 硬件编码组件。

## 1. 获取并烧录镜像

- **下载**：在 GitHub Actions 的 `Build PiKVM` 成功记录中下载 `pikvm-zero3-image`，解压 ZIP。
- **自行构建**：在支持特权 Docker 和 loop 设备的 ARM64 Linux 主机上，从仓库根目录执行 `make image BOARD=zero3 IMAGE_XZ=1`。镜像位于 `images/v2-hdmi-zero3/aarch64/`。

在镜像目录执行 `sha256sum -c *-[0-9]*.img.xz.sha256`。校验通过后，将 `.img.xz` 解压为 `.img`，用烧录工具写入整张卡。**烧录会清空卡内数据。**

## 2. 接线并启动

1. 断电插卡，用排线将 LT6911C 接到 ZERO 3 的 CSI 接口。
2. 将被控电脑的 HDMI 输出接到 **LT6911C 的 HDMI 输入**，用 USB 数据线连接电脑和 ZERO 3 的 OTG 口，以使用远程键鼠和虚拟介质。
3. 接入有 DHCP 的可信有线网络，再上电。首次启动会生成密钥和证书，并将虚拟介质分区 `PIMSD` 扩展到剩余空间。根分区大小不变，初始化期间请勿断电。

## 3. 登录并改密

在路由器的 DHCP 列表中查找设备 IP。浏览器打开 `https://设备IP/`，用 `admin` / `admin` 登录。SSH 默认账号为 `root`，密码为 `root`。

首次通过 SSH 登录后，依次修改系统和 Web 密码，再恢复只读模式：

```sh
rw
passwd
kvmd-htpasswd set admin
ro
```

IPMI 使用独立凭据，默认 `admin` / `admin`，启用前请单独修改。

串口使用 **1500000 8N1、无流控**，在 `login:` 输入系统账号。旧版卡请先[备份迁移](README.md#从旧卡迁移)。

低延迟优先选 **1080p60 + 有线局域网 + WebRTC**，实测视频延迟中位数约 60 ms。
匹配的 J2 采集卡还提供 1440p60、最高 3840×2160@30 输入，4K 实测编码约 28 fps。
切换分辨率后请等几秒让 HDMI 重新锁定；Direct H.264
长时间无画面会自动重连。仍无画面时，先让被控机输出 1080p60 再排查。

`/boot/bootEnv.txt` 默认 `verbosity=4`，排查启动时可改为 `7`。microSD 默认自动协商高速模式，
仅在卡不稳定时添加 `sd_safe=1` 降速。版本管理、扩容和采集排查见[完整文档](README.md)。
