# 目标布局

构建入口是 `make image BOARD=zero3`。板卡 ID 用小写字母、数字、连字符或下划线，
与产品展示名、芯片族和上游 DTS 名称分开。`zero3` 已上板，`station-p2-rk628d` 仅做构建验证。

```text
boards/<id>/
  board.env               # Make 和 Bash 均可读取的字面量，声明 SOC、FAMILY、架构、机型及引导位置
  disk.conf               # 分区、文件系统与挂载点
  installed.lock          # 此板最终安装的全部包（含依赖）
  boot/ patches/          # 启动参数及可选补丁（ZERO 3 在独立源码仓库维护）
  packages/               # kvmd-platform-<id>、uboot-<id> 等板级包
  stage-boot.sh           # RK 板级引导文件安装和设备树验证
  stage/Dockerfile.part   # 可选，覆盖 SOC 共用的 board 阶段
  verify.sh tests/        # 根文件系统断言、启动与扩容测试
platforms/<soc>/          # 例如 rockchip：跨 BSP 共用的配方、打包逻辑、stage 和测试
platforms/<family>/
  platform.conf           # 源码地址及平台参数
  firmware-inputs.sh      # 向缓存键输出固件版本、配置和板级文件摘要
  firmware.sh             # 生成 build/artifacts/ 与 firmware.sha256
  tags.sh versions.sh     # 发布归档和按包名排序的预期版本表
  makepkg.sh packages/    # 构建顺序和芯片族专用配方
packages/                 # 可复用的采集驱动、PiKVM 补丁包
config/                   # versions.env、工具链和系统软件包锁
vendor/                   # 固定 tag 源码、构建工具快照和官方签名包，见 vendor/README.md
scripts/ docker/ stages/  # 通用编排、构建环境、共享系统阶段
```

1. 同芯片族新增板卡：建立 `boards/<id>/`，填好 `board.env`。`SOC=rockchip` 复用 RKMPP、
   首次扩容和服务测试。`FAMILY=rk35xx` 为 ZERO 3 BSP，`FAMILY=firefly-rk35xx` 为厂商 5.10。
   板级包中的 `_pst_mib`、`_root_mib` 必须与 `disk.conf` 起点一致。
   `BOOT_IMAGE` 是组合引导文件，`BOOT_SECTOR` 的单位为 512 字节。检查 GPT 预留区。
2. 新芯片族（例如 sunxi）：在 `platforms/<soc>/` 实现可跨 BSP 复用的部分，在
   `platforms/<family>/` 放置相应的 BSP，不复用 RK 专用编码包和固件检查。
   通用入口假设原生 aarch64、Arch ARM、单个 SD 引导文件。
   `BOOT_SANDBOX=1` 才向 `tests/test-boot.sh` 提供主线 U-Boot 归档，其他板自行验证镜像。不同引导布局需显式扩展写盘和测试步骤。源码归档用 tag 和摘要锁定，固件仓库用完整提交锁定。
3. 公共、SOC、FAMILY、板级四层配方目录不能有同名包。`versions.sh` 输出 `包名 版本-发行号 来源`；
   `makepkg.sh` 调用 `build` 生成所需包。公共归档锁覆盖所有已注册板卡和工具环境的
   依赖并集，同名外部包须使用同一版本。新增依赖后同步更新板级安装清单和公共锁，
   `make update-local-lock` 只更新本板已有本地包的版本，不会添加新包名。
4. `./print_targets.py` 自动发现目标。逐板执行 `make check-locks`、
   `make image TEST_BOOT=1 TEST_GROW=1` 和 `make verify`，均指定相同 `BOARD`；
   将构建验证通过的目标加入 CI 的 `matrix.board`。`make -f build_all.mk` 串行构建；
   工作目录及 `build/` 缓存为共享资源，不要在同一工作树并发构建多个目标。
