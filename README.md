# PiKVM OS 构建仓库

**[快速上手（简洁版）](QUICKSTART.md)**：获取镜像、烧录、接线和首次登录。

[本仓库](https://github.com/chainsx/pikvm-build)基于官方 [pikvm/os](https://github.com/pikvm/os) 和
[pi-builder](https://github.com/mdevaev/pi-builder)，支持两个 ARM64 构建目标：

| BOARD | 硬件 | 启动方案 | 验证范围 |
| --- | --- | --- | --- |
| `zero3`（默认） | Radxa ZERO 3 / RK3566 + LT6911C | 6.1 BSP、主线 U-Boot、`boot.scr` | 已上板 |
| `station-p2-rk628d` | Firefly Station P2 / RK3568 + RK628D | 5.10 BSP、厂商 U-Boot、extlinux | 构建和离线检查，待上板 |

系统为 Arch Linux ARM aarch64，使用官方
PiKVM 的 `kvmd` 和 `ustreamer`，为 KVM 服务单独打包低延迟补丁，视频编码走 Rockchip MPP。

## 构建

`BOARD=zero3` 是默认目标，针对带以太网的版本。`./print_targets.py` 列出可用板卡；
[添加板卡与平台](boards/README.md) 说明了目录和接口。新增平台不代表已有镜像支持。

使用原生 ARM64 Linux、Docker、Git、GNU make、Bash、Python 3.10+、curl、
gzip、xz 和 GNU coreutils。Docker 需要能运行特权容器并访问 loop 设备。

```sh
make versions            # 显示所选板卡本地包的版本和源码来源
make packages            # 自动构建固件和 Arch 软件包
make os                  # 创建并校验系统 Docker 镜像
make image BOARD=zero3 IMAGE_XZ=1 TEST_BOOT=1 TEST_GROW=1  # 可直接执行
make verify              # 复查最近构建的包和系统
```

输出目录：`build/packages/`（软件包与 `SHA256SUMS`）、`build/manifest/`
（源码版本、构建输入、包清单和校验值）、`images/v2-hdmi-<BOARD>/aarch64/`
（镜像和校验文件）。在相应目录执行 `sha256sum -c SHA256SUMS` 或
`sha256sum -c *-latest.img.xz.sha256`。`make firmware` 显式重新执行固件编译；
日常构建会核验输入和缓存文件的摘要。

默认登录为 **root/root、Web admin/admin、IPMI admin/admin**。请先在可信网络中
改密再接入其他网络。可以复制 `config.example.mk` 为已忽略的 `config.mk`
覆盖默认值；不要公开含私密参数的 Docker 构建缓存、日志或镜像。
`make install CARD=/dev/sdX` 会重新分区、格式化并写入引导数据，**会清空目标盘**。

## Station P2 RK628D（待上板）

```sh
make image BOARD=station-p2-rk628d IMAGE_XZ=1 TEST_BOOT=1 TEST_GROW=1
make verify BOARD=station-p2-rk628d
```

对应 [firefly-rk356x 板卡配置](https://github.com/chainsx/build/blob/1de0add3112ca869cb5b23cf4c6cfd409f183285/config/boards/station-p2-rk628d.csc)
及[系列配置](https://github.com/chainsx/build/blob/1de0add3112ca869cb5b23cf4c6cfd409f183285/config/sources/families/firefly-rk35xx.conf)。
只针对带 RK628D 的版本，目标介质为 microSD。不与 ZERO 3 混用镜像、引导文件或软件包。
构建和校验须指定相同 `BOARD`，同一工作目录内不要并发构建两块板。

- `firefly-rk356x_defconfig`，DDR 1560 MHz、SPL、BL31、BL32。第 64 扇区放 IDB，
  第 16384、24576 扇区放两份 FIT。U-Boot 零倒计时，从 `mmc 1:1` 读取
  `/extlinux/extlinux.conf`，根分区使用 `mmc 1:3` 的 PARTUUID。
- `/boot/rk-kernel.dtb` 供厂商引导早期使用；Linux 加载 `/boot/Image` 和
  `/boot/dtb/rockchip/rk3568-firefly-roc-pc-se_tf-hdmi-mipi-rk628.dtb`。
  沿用 PiKVM 只读根分区和 UART2 `ttyS2`（1500000 8N1），不使用 `bootEnv.txt` 或 FIQ 调试器。
- RK628D 驱动内建，四通道 CSI-2 接 RKCIF。通道 0 转发 HDMI 时序和信号变化，
  `/dev/kvmd-video` 使用同一套 uStreamer、RKMPP 和 Janus 配置，不安装 LT6911C DKMS。
  上板后仍要核对冷启动、网口、串口、HDMI 锁定与色序、切换分辨率、实际硬编及 OTG 键鼠和虚拟介质。
  本文 ZERO 3 的延迟、帧率和分辨率实测不适用于这块板。

## 紧凑镜像与首次启动

解压后的镜像是 **4095 MiB**，建议烧录到 **8 GB 或更大**的存储卡。不要用标称
4 GB 的卡，容量小于镜像。前 16 MiB 放 GPT 和引导程序，末尾为备份 GPT 留出
1 MiB，分区定义见 `boards/<BOARD>/disk.conf`。下表为 ZERO 3；Station P2 的 PIBOOT 为 256 MiB、PIROOT 为 3566 MiB，其余大小不变：

| GPT | 标签 | 初始大小 | 挂载点 |
| --- | --- | ---: | --- |
| 1 | PIBOOT | 128 MiB | `/boot` |
| 2 | PIPST | 128 MiB | `/var/lib/kvmd/pst` |
| 3 | PIROOT | 3694 MiB | `/` |
| 4 | PIMSD | 128 MiB | `/var/lib/kvmd/msd` |

**自动扩容的是虚拟介质分区 `PIMSD`，不是系统根分区。** 首次开机时保留
`/boot/pikvm.txt` 中的 `FIRST_BOOT=1`，不要断电。`kvmd-platform-<BOARD>` 为
`kvmd-bootconfig.service` 提供配置和脚本，在内存中替换原有的格式化步骤，
保留 PiKVM 的 SSH 密钥、证书等初始化，不修改 `kvmd` 软件包的文件。

脚本从已挂载的根分区确定磁盘，核对四个挂载点、GPT 布局、文件系统和标签，
再将备份 GPT 移至盘尾，扩展第 4 分区和其中的 ext4，保留 UUID 和已有数据。
只在扩展文件系统时将 `PIMSD` 临时切为可写，完成后恢复只读。布局不匹配会中止；
若扩容失败，首次启动标记仍在，排除问题后重启可重试。正常初始化完成后，
PiKVM 删除该标记文件，后续启动不再扩容。可在板上检查：

```sh
journalctl -b -u kvmd-bootconfig
lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINTS
df -h / /var/lib/kvmd/msd
```

`make image IMAGE_XZ=1 TEST_BOOT=1 TEST_GROW=1` 在压缩前执行两项检查，ARM64 CI 默认开启：

- ZERO 3 的 `TEST_BOOT` 在 1 GiB U-Boot 沙箱中读取成品镜像的 GPT 和 FAT，执行 `boot.scr`，
  验证 LZ4 解压、默认 UHS 与手动降速、eMMC 参数、UART2、LT6911C/RKCIF 节点和根分区 PARTUUID。只模拟到移交 Linux。
- Station P2 的 `TEST_BOOT` 检查 FAT、SPL、两份 FIT 的载荷摘要及内嵌引导命令，不模拟 CPU 执行。
- `TEST_GROW` 用镜像副本模拟 8 GiB 介质，验证布局错误时中止、首次初始化、扩容、
  重复执行、只读恢复和数据保留。Station P2 还比对 FAT 上的内核、两份 DTB 和 extlinux 配置。

## ZERO 3 启动与计时

- 主线 U-Boot **0 秒倒计时**，不探测网络、不扫描 USB，直接加载 microSD 第 1 分区的
  `boot.scr`。失败时停留在串口提示符 `=>`。需要中断启动时，上电时连续发送 `Ctrl+C`，
  在提示符下可用 `mmc list`、`ls mmc 1:1` 检查卡，输入 `boot` 重试。
- UART2 为 **1500000 8N1**，关闭软、硬件流控。内核用 8250 `ttyS2` 接管早期串口，
  `serial-getty@ttyS2.service` 提供密码登录。`/boot/bootEnv.txt` 默认 `verbosity=4`，
  调试时可改成 `7`。升级旧卡时检查是否保留了旧值或生成了 `.pacnew`。
- U-Boot 优先加载 `Image.lz4`，直接解压到内核地址；找不到压缩文件时才尝试旧的
  `Image`。新包只装压缩版本。默认不查找 `uInitrd`，如需使用，在
  `/boot/bootEnv.txt` 中设置 `use_initrd=yes` 并放入 `/boot/uInitrd`。
- Linux 让 microSD 控制器等待 I/O 电压域就绪，再与卡协商速度。默认允许 SDR104，
  不强制电压。**只有遇到不稳定的卡**才在 `bootEnv.txt` 增加 `sd_safe=1`，
  退回 3.3 V / 50 MHz；删除该行即可恢复。该选项不改变 eMMC。
- DHCP 异步运行。启动时并行加载 Web 服务和 USB 配置所需的 Python 模块，
  `kvmd` 主程序等 OTG 配置及本机键鼠设备初始化后再访问 HID，不等被控机上线。
  本机设备最多等 3 秒，运行时 USB 重配置仍用原延时。如遇 USB 兼容性问题，
  可在 `/etc/kvmd/override.yaml` 中设置 `otg: {init_delay: 3.0}`。
- 板级启动器兼容 RK 6.1 的 USB 接口：跳过缺失的 HID 名称、写入唤醒、独立光驱标识
  属性，默认不声明远程唤醒能力。标准键鼠报告和虚拟介质仍由 PiKVM 配置。

**重启实测**：同一张 SA32G 卡，首次扩容和密钥生成已经完成。用同一个主机时钟
记录串口首条 DDR 日志和带认证的 HTTPS `GET /api/streamer` 首次返回 200。
这不是从接通电源起算，也不是首次烧录开机；网络和 DHCP 会影响结果。

| 阶段 | 优化前 | 优化后，两次重启 |
| --- | ---: | ---: |
| DDR → `Starting kernel ...` | 5.58 s | 4.38 / 4.40 s |
| `systemd-analyze time`（不含固件） | 22.72 s | 17.79 / 17.95 s |
| DDR → 认证 API 就绪 | 31.67 s | 25.50 / 25.61 s |

内核读取从 3.96 秒降至 1.61 秒，另花 1.17 秒解压。Nginx 可比后端先就绪，
此时 API 可能短暂返回 502，不能只用端口开放或 systemd 目标到达时间判断可用性。

**只读测速**：在构建机执行 `ssh root@板卡IP 'bash -s' < boards/zero3/tests/test-storage.sh`。
脚本自动定位根分区所在的卡，在 256、512、768 MiB 处分别直读 128 MiB，不写盘。
同卡空闲时，50 MHz 三次均为 22.6 MB/s，SDR104（实际 148.5 MHz、1.8 V）
为 61.6 / 60.9 / 60.6 MB/s。eMMC 节点仍为 8 线、最高 200 MHz，本次板上无 eMMC 可测。

在板上查看启动关键路径：

```sh
systemd-analyze time
systemd-analyze critical-chain kvmd-nginx.service
journalctl -b -o short-monotonic -u kvmd-otg -u kvmd -u kvmd-nginx
```

## 从旧卡迁移

板级包、引导包和构建目标现在统一以 `zero3` 命名。旧命名的卡建议备份配置、
PST 和虚拟介质后重刷，不要直接混装新旧平台包。旧版 `2017.09` 停在 `Net:`、
无串口提示或采集链路未绑定时，仅改 `bootEnv.txt` 不能修复旧的引导或设备树。

## ZERO 3 视频与延迟

优先使用有线局域网和 WebRTC。默认静态 Janus 不依赖外部 STUN，跨 NAT 时请另配
ICE 或改用 HTTPS 下的 Direct H.264。MJPEG 可用于排查兼容性。将浏览器缩放设为
100%，查看细字时用原始分辨率，避免二次缩放。

| HDMI 输入 | 使用建议 |
| --- | --- |
| 1280×720 / 1920×1080，60 Hz | 低延迟交互首选；默认首选时序为 1080p60 |
| 2560×1440，60 Hz（QHD） | 桌面与文字，使用 259.2 MHz、2880×1500 总时序 |
| 3840×2160，30 Hz（UHD） | 细节优先，267.96 MHz、4060×2200 总时序；不支持 4K60 |

**软件上限是 3840×2160@30 输入，不是 4096 宽或 4K60。** 驱动还枚举 UHD 的
15、20、23.976、24、25、29.97 Hz；实际可选模式取决于源端和 EDID。上述 UHD 使用
缩减消隐时序，不能假设只输出 297 MHz 标准时序的设备也能工作。板级 udev 规则只为
`fdf40000.rkvenc` 选择已有的 400 MHz 性能档，空闲时仍由运行时电源管理挂起。
本板 4K 单帧硬编码约 34 ms，超过 30 fps 的 33.3 ms 预算，连续编码约 28 fps。
J2 接收器仅在完整出厂 EDID 匹配时修改 RAM，
不写 EEPROM，不覆盖自定义 EDID。若信号源不接受这些时序，可在
`/etc/modprobe.d/lt6911c.conf` 中写入
`options lt6911c kvm_edid=0` 后重启采集板，恢复原时序列表。

默认启用 DMA 采集、5 个采集缓冲和 RKMPP H.264，目标 60 fps（UHD 最高 30）、
12 Mbit/s、GOP 30，MJPEG 质量 90。编码跟不上时优先处理最新采集帧，不降低分辨率。
按输入速率分散跳帧，避免把瞬时 61 fps 误限到 30。用 1080p60 输入，网页限帧
24 / 25 / 30 / 50 / 60 均已验证；这是输出限帧，不是五种 HDMI 输入时序。
Direct H.264 限制每个客户端的待发帧数；前台页面久未绘制画面时请求关键帧，
约 4 秒仍无画面则自动重连。鼠标静止后的首次移动立即发送，连续移动按网页设置的
间隔合并，点击前先发剩余位移。

**局域网低延迟**：私有 Janus 插件对未传输音频的 WebRTC 视频提示使用零播放缓冲，
不改变实际 GOP；浏览器可忽略提示。若网络抖动导致卡顿，可在可写模式下执行
`systemctl edit kvmd-janus-static.service`，在 `[Service]` 下写入
`Environment=PIKVM_ZERO_PLAYOUT=0`，然后执行 `systemctl daemon-reload` 和
`systemctl restart kvmd-janus-static`，恢复只读后重新连接。此开关不影响 Direct 或 MJPEG。

**实机参考值**：ZERO 3（1 GiB）、有线局域网、单个无 GPU 加速的 Chromium 客户端、
WebRTC 默认参数。每个模式采样 12 秒，视频延迟已校正源端与浏览器的时钟偏差。
浏览器采样 fps 只计读到的不同时间码，不能用来推断编码器掉帧。

| HDMI 输入 | RKVENC fps | 浏览器采样 fps | 视频中位数 / P95 | 鼠标到画面中位数 |
| --- | ---: | ---: | ---: | ---: |
| 720p60 | 60.0 | 59.6 | 53.7 / 59.7 ms | 70.0 ms |
| 1080p60 | 60.0 | 56.1 | 58.7 / 69.7 ms | 84.9 ms |
| 1440p60 | 60.1 | 50.4 | 77.7 / 88.7 ms | 108.4 ms |
| 2160p30 | 28.0 | 27.5 | 163.7 / 186.7 ms | 212.3 ms |

**1080p60 分段排查**：采集帧时间戳到出队约 17 ms，出队到编码线程排队中位数
接近 0，硬编码和交付约 10 ms。主要改善在浏览器：WebRTC 抖动缓冲累计均值由
约 7.6 降到 0.5 ms，接收至提交显示的中位数从 27.2 降到 3.8 ms。各段会重叠，
不能直接相加。相同图案下旧版本端到端中位数为 81.8–83.5 ms；新版单独采样
22 秒（1184 个时间码），中位数 59.6 ms、P95 71.6 ms，105 次鼠标回显中位数
84.8 ms、P95 110 ms。这里的终点是浏览器读到画面，不含实体显示器扫描。

1080p60 连播约 120 秒，浏览器解码 7212 帧、丢弃 10 帧；UHD 连播约 90 秒，
解码 2530 帧、丢弃 0 帧。两次均无 RTP 丢包或冻结。上述四种模式之间的 14 次切换
均恢复，从源端发起切换到显示新色条用时 2.58–4.36 秒，中位数 2.80 秒。
另测 1080p → 1024×768 → 800×600 → 1080p，均恢复到约 60 fps。
切换期间会短暂停画，以上延迟只统计稳定播放阶段。

有一次打开页面时未建立视频；之后 20 次刷新、8 次停流后重开和 20 次全新浏览器
配置测试均未复现。若重现，请记录浏览器控制台、`/api/streamer` 的 `source` 与
`sinks.h264.has_clients`，再刷新页面，便于区分 HDMI 失锁和浏览器未订阅。

**复测**：源端与浏览器先校时。被采集主机在图形桌面运行
`python3 tools/latency/pattern.py 60`（需 GTK4、PyGObject 和 Cairo），在前台
PiKVM `/kvm/` 页的开发者工具中运行 `tools/latency/measure.js`。默认采样 15 秒，
返回不同时间戳的采样帧率、延迟中位数、P95 和最大间隔；支持的浏览器还会返回
接收至提交显示、预计显示和解码耗时。可在末尾调用时传入
`(15, 偏差毫秒)`，偏差为源端时钟减浏览器时钟。默认仅测视频，不发送输入事件。

**可选鼠标闭环测试**：仅在独占测试桌面、全屏图案、绝对鼠标模式下，将脚本末尾
`})();` 改为 `})(15, 0, true);`，测试中不要触碰鼠标。网页会交替移动被控机的指针，
不点击、不发键盘事件。`mouseToVideo` 统计从网页鼠标事件经 WebSocket、USB HID、
被控机重绘到浏览器读回响应色块的时间，使用同一个浏览器时钟，无须校时。
两种测试都不保存截图，包含桌面合成和浏览器采样开销，不包含实体显示器扫描。
不要在满载编译时测客户端。

## 版本与更新流程

`config/versions.env` 是版本入口。[源码归档与独立仓库](vendor/README.md)
列出了备份位置、上游链接、提交和维护分支。五个采集与编码包使用 `vendor/sources/`
内的原始 tag 源码，`make fetch-tags` 只核验摘要并放入 `build/downloads/tags/`，
常规构建不会联网拉取这些源码。缺失或损坏时中止，不回退到缓存、分支或 `latest`。
构建工具快照和三个直接耦合的 PiKVM 签名包也已纳入仓库，**不等于整个镜像能离线构建**。
ZERO 3 的内核和 U-Boot 分别按 `KERNEL_REF` 和 `UBOOT_REF` 检出，板级改动已提交到各自的源码仓库。
`build/manifest/tag-sources.lock` 记录实际使用的 tag 和摘要；`firmware-sources.lock` 记录内核、U-Boot 和 rkbin 的精确提交。Station P2 不使用下表前两个包。

| 软件包 | 上游基线 | Arch 包版本 |
| --- | --- | --- |
| `uboot-zero3` | `v2025.10` + PiKVM 分支改动 | `2025.10-2` |
| `lt6911c-dkms` | `v0.1` | `0.6-7` |
| `ustreamer-lowlatency` | `v6.67` | `6.67-3` |
| `rockchip-mpp` | `1.1.0` | `1.3.10-2` |
| `v4l-utils-rkmpp` | `v4l-utils-1.32.0` | `1.32.0-2` |
| `libv4l-rkmpp` | `1.9.0` | `1.9.0-5` |

驱动的 `pkgver` 取自 `dkms.conf`，MPP 使用 `rockchip_mpp.pc` 的版本，两者与
仓库 tag 不同。驱动和 DTBO 共用同一份源码。保留的 ZERO 3 采集及 M2M 修复
见 `packages/` 和 `platforms/rockchip/packages/` 下对应的补丁，补丁本身也由 `PKGBUILD` 校验。

**只升级自建包**：修改对应的 `*_TAG` 和归档 SHA-256，核对补丁及 `*_VERSION`。
同版本改动递增 `*_PKGREL`，上游包版本升级时重置为 1。若精确依赖发生变化，
同时递增依赖方的发行号。构建会比对 `pacman -Qp` 的实际结果。

```sh
# 仅当变更上游 tag 或摘要时，先运行 scripts/fetch-tags.sh --vendor-update 联网更新归档
make fetch-tags           # 从本仓库校验并准备五个 tag 归档
make update-local-lock    # 编译后只更新 installed.lock 中的本地包，不刷新系统依赖
make check-locks
make image IMAGE_XZ=1 TEST_BOOT=1 TEST_GROW=1
make verify
```

**板级固件与工具**：现有 BSP 6.1 标签不包含所需的 ZERO 3 适配，
rkbin、pi-builder、linux-profile 无对应发布标签，均锁定完整的 Git 提交，拒绝分支。
`kvmd-platform-zero3` 来自本仓库，不拉取远端源码。

**系统依赖**：`config/arch-packages.lock` 固定 Arch ARM 和 PiKVM 的包名、版本、
仓库、文件名及 SHA-256。构建时验签后使用本地仓库。Debian 工具链使用镜像 digest、
快照日期、`toolchain.lock` 和 `debian-packages.lock`。`build-deps.lock`、
`toolbox.lock` 和 `boards/<板卡>/installed.lock` 分别核验打包环境、工具箱及目标系统。
仅在需要整体升级时运行 `make update-lock`，检查 `git diff -- config/ boards/` 后再构建。
若旧包下架，应恢复 `build/downloads/arch/`（含 `.sig`）或通过 `config.mk`
指定保留旧包的镜像源，构建不会自动改用新版。

## pacman 软件包

在独立的 Arch ARM 容器中以普通用户执行 `makepkg`。目标系统只用 `pacman -U`
安装这些包，不通过 `cmake --install` 或 `meson install` 直接写入目标文件系统。

| 包 | 内容 |
| --- | --- |
| `linux-firefly-rk35xx` | Station P2：内核、模块、头文件、DTB、AP6275S 固件和 extlinux 配置 |
| `uboot-station-p2-rk628d` | Station P2：SD 引导文件和 rkbin 许可证，不自动写盘 |
| `linux-rk35xx` | RK BSP 6.1 内核、模块、配套 DKMS 头文件、DTB、LT6911C DTBO 和 boot 脚本 |
| `uboot-zero3` | `/usr/lib/u-boot/zero3/u-boot-rockchip.bin` 和 rkbin 许可证 |
| `lt6911c-dkms` | `/usr/src/lt6911c-<版本>`，DKMS 针对实际 BSP ABI 生成 `.ko` |
| `rockchip-mpp` | `/opt/rkmpp` 下的 MPP 库和头文件 |
| `v4l-utils-rkmpp` | 支持 mmap 插件的私有 libv4l2，不覆盖系统 `v4l-utils` |
| `libv4l-rkmpp` | V4L2 M2M 插件，依赖精确版本的前两个库 |
| `ustreamer-lowlatency` | `/usr/lib/pikvm/ustreamer` 和仅静态 Janus 服务使用的私有插件，不覆盖官方插件或 Python 接口 |
| `kvmd-lowlatency` | 从锁定的官方 `kvmd` 包生成服务私有的 Web、媒体队列与健康监控补丁 |
| `kvmd-platform-<BOARD>` | kvmd 板级配置、udev、tmpfiles、模块加载、硬件编码启动脚本和首次扩容 |

在已适配的 ZERO 3 上更新整套本地包时，先校验下载来源和摘要，执行 `rw`。
用 `findmnt /` 和 `findmnt /boot` 确认两个挂载点均可写；若 `/boot` 仍只读，先用
`mount -o remount,rw /boot`。执行 `pacman -U ./*.pkg.tar.zst`，检查 `dkms status`
和 `/boot` 内容后 `sync` 并重启。`uboot-zero3` 安装或升级
**不自动写裸盘**，更新 SPL/FIT 推荐重新烧录镜像。`/boot/bootEnv.txt` 是
pacman 备份配置，旧镜像升级前请备份并迁移自定义启动参数。镜像内的版本记录位于 `/usr/share/pikvm/build/`。

## ZERO 3 平台与实机检查

- `boards/zero3/board.env` 选择 `platforms/rk35xx/`，使用
  [linux-rockchip 6.1 BSP](https://github.com/chainsx/linux-rockchip/tree/pikvm-rk-6.1-rkr7.2)、
  [基于主线的 U-Boot](https://github.com/chainsx/u-boot-rk356x/tree/pikvm/v2025.10) 和
  [Rockchip 官方 rkbin](https://github.com/rockchip-linux/rkbin)。
  Binman 将 DDR 初始化、SPL、BL31 和 U-Boot FIT 打包为 `u-boot-rockchip.bin`。
  从第 64 扇区写入并逐字节比对，FIT 位于第 16384 扇区。
- 启动脚本导入 `bootEnv.txt`，通过 GPT 第 3 分区 PARTUUID 直启内核，
  在基础 DTB 上应用来自 LT6911C 发布归档的四 lane CSI-2 overlay。
- ZERO 3 内核让标记为 `pikvm,lt6911c` 的 RKCIF 保留待绑定的子设备，
  等 DKMS 模块注册后完成媒体链路。通道 0 转发 HDMI 时序和信号变化事件，
  供 uStreamer 的 `--dv-timings` 自动协商分辨率。仅在 `pikvm,continuous-csi` 节点上，
  启流时检测四条数据线的消隐期，优先在连续空闲 100 µs 后释放解析器复位，
  55 ms 后缩短到 48 µs，120 ms 仍未检测到边界则记录警告并按常规流程启流。
  连续发送的桥接芯片起始帧号可能非零；初次接入记为
  `Attached to running CSI frame sequence`，仍保留计数。
- 启流失败时清理媒体管线和空闲的 DMA 备用缓冲。切换分辨率前校验备用缓冲
  容量，避免 4K 采集复用较小的映射；其他通道正在使用时拒绝替换。
- udev 将 `stream_cif_mipi_id0` 映射为 `/dev/kvmd-video`。`ustreamer-encoder`
  仅对 ustreamer 进程加载 `/opt/rkmpp` 的 libv4l2 和 MPP 插件，用两个 M2M
  设备提供 MJPEG 和 H.264；缺失 VPU 节点时降级至 CPU JPEG，禁用 H.264。

```sh
uname -r
pacman -Q linux-rk35xx uboot-zero3 lt6911c-dkms rockchip-mpp v4l-utils-rkmpp libv4l-rkmpp ustreamer-lowlatency kvmd-lowlatency kvmd-platform-zero3
dkms status
systemctl status serial-getty@ttyS2 --no-pager
journalctl -kb | grep -Ei 'ttyS2|lt6911c|rkcif|mpp_service'
ls -l /dev/kvmd-video /dev/mpp_service /dev/video-enc-*
cat /sys/class/devfreq/fdf40000.rkvenc/{governor,cur_freq,device/power/runtime_status}
# 保持网页 KVM 窗口打开，检查视频源是否 online 及实际编码器类型
curl -fsS --unix-socket /run/kvmd/ustreamer.sock http://localhost/state
journalctl -b -u kvmd --no-pager | tail -80
# 关闭 KVM 客户端，等 uStreamer 退出后再直接采集
v4l2-ctl -d /dev/kvmd-video --query-dv-timings
timeout 10 v4l2-ctl -d /dev/kvmd-video --set-dv-bt-timings=query --set-fmt-video=pixelformat=YUYV --stream-mmap=4 --stream-count=60 --stream-to=/dev/null
```

`LT6911C ID 0x1605` 只表示 I²C 可读。先看 `keeping async notifier for LT6911C`
和 `Async subdev notifier completed`，再看 `HDMI 宽x高`。若没有时序锁定，先用
1080p60 的非受保护 HDMI 输出验证。时序正常但无图时，检查 `kvmd` 的 M2M/MPP 报错。
也可在构建机运行 `ssh root@板卡IP 'bash -s -- 8' < boards/zero3/tests/test-capture.sh`。
关闭所有 KVM 客户端并保持 HDMI 输入不变。脚本反复启停，核对实际收到的 YUYV 字节数、
每次 DMA 备用缓冲分配及本次内核错误，不保存图像。切换分辨率时旧帧可能被截断；持续出现 CRC 或帧边界错误则不正常。

GitHub Actions 使用 `ubuntu-24.04-arm`，分别上传引导文件、软件包、构建清单和系统镜像。
`make check-repository` 检查 Git 工作树中的路径和内容，仅放行指定的上游仓库地址。
本地构建检查包括包归属、`pacman -Qkk`、DKMS、伪终端登录提示、动态链接及系统文件扫描。
这些检查不替代 ZERO 3 上的冷启动、HDMI 热插拔、实际 MPP 编码及 USB OTG 测试。
