# 添加板卡

参照 [zero3](zero3/) 或 [station-p2-rk628d](station-p2-rk628d/) 创建 `boards/<id>/`。板卡 ID 使用小写字母、数字、连字符或下划线。

| 文件 | 用途 |
| --- | --- |
| `board.env` | 声明 SOC、FAMILY、架构和引导参数，使用 Make 与 Bash 通用的字面量 |
| `disk.conf` | 定义分区和挂载点，起点须与板级包的 `_pst_mib`、`_root_mib` 一致 |
| `boot/`、`stage-boot.sh` | 提供启动配置，安装引导文件并检查设备树 |
| `packages/`、`installed.lock` | 保存板级配方和完整安装清单 |
| `verify.sh`、`tests/` | 检查根文件系统、启动文件和扩容流程 |

`platforms/<soc>/` 存放共用配方，`platforms/<family>/` 定义 BSP 源码、固件构建和打包顺序。
`BOOT_SECTOR` 以 512 字节为单位。设置 `BOOT_SANDBOX=1` 后，启动测试从标准输入读取 U-Boot 源码归档。

公共、SOC、FAMILY 和板级配方的包名须唯一。新增依赖时同步更新板级清单和公共依赖锁。

```sh
./print_targets.py
export BOARD=zero3  # 替换为新板卡 ID
make check-locks
make image TEST_BOOT=1 TEST_GROW=1
make verify
```

将新板卡加入 [GitHub Actions](../.github/workflows/build.yml) 的 `matrix.board`。
