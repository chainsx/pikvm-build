# PiKVM 快速上手

## 1. 下载并烧录

从 [Build PiKVM](https://github.com/chainsx/pikvm-build/actions/workflows/build.yml) 的成功记录中下载对应镜像并解压 ZIP，也可[自行构建](README.md#构建镜像)。

| 板卡 | 下载文件 |
| --- | --- |
| Radxa ZERO 3E + LT6911C | `pikvm-zero3-image` |
| Firefly Station P2 + RK628D | `pikvm-station-p2-rk628d-image` |

在镜像目录运行 `sha256sum -c *-[0-9]*.img.xz.sha256`。校验通过后，将 `.img.xz` 解压为 `.img`，写入 **8 GB 或更大的 microSD 卡**。**烧录会清空整张卡，请先备份配置和虚拟介质。**

## 2. 接线并启动

1. 断电插卡。ZERO 3E 需用排线将 LT6911C 接到 CSI 接口。
2. 将被控电脑的 HDMI 输出接到采集端的 HDMI 输入，用 USB 数据线连接电脑与板卡的 OTG 口。
3. 接入启用 DHCP 的可信有线网络，再上电。首次启动会生成密钥和证书，并将虚拟介质分区 `PIMSD` 扩展到剩余空间。请勿断电。

## 3. 登录并改密

在路由器的 DHCP 列表中查找板卡 IP。浏览器打开 `https://板卡IP/`，用 `admin/admin` 登录。
通过 SSH 用 `root/root` 登录，依次修改系统和 Web 密码，再恢复只读模式。

```sh
rw
passwd
kvmd-htpasswd set admin
ro
```

IPMI 默认也使用 `admin/admin`，启用前需单独改密。

## 常见问题

- **无画面**：确认 HDMI 接入采集端，先将被控电脑设为 1080p60，等待信号锁定。低延迟优先使用有线网络和 WebRTC。
- **启动异常**：串口使用 `1500000 8N1`，关闭流控。ZERO 3E 可在 `/boot/bootEnv.txt` 中设置 `verbosity=7` 查看详细日志。若 microSD 不稳定，可添加 `sd_safe=1` 降速。
