# Add a board

Create `boards/<id>/` using [zero3](zero3/) or [station-p2-rk628d](station-p2-rk628d/) as a template. Use lowercase letters, digits, hyphens and underscores in the board ID.

| Files | Purpose |
| --- | --- |
| `board.env` | Define `SOC`, `FAMILY`, architecture and boot parameters using literal values that both Make and Bash can read |
| `disk.conf` | Define partitions and mount points. Match the partition offsets to `_pst_mib` and `_root_mib` in the board package |
| `boot/`, `stage-boot.sh` | Configure boot, install boot files and check the device tree |
| `network/*.network` (optional) | Add board-specific systemd-networkd profiles alongside the shared `eth0.network` |
| `packages/`, `installed.lock` | Store board-specific recipes and the full list of installed packages |
| `verify.sh`, `tests/` | Check the root filesystem, boot files and partition expansion |

Shared recipes live in `platforms/<soc>/`. Define BSP sources, firmware builds and package order in `platforms/<family>/`.
Specify `BOOT_SECTOR` in 512-byte sectors. With `BOOT_SANDBOX=1`, the boot test reads the U-Boot source archive from standard input.

Package names must be unique across common, SoC, family and board recipes. When adding dependencies, update the board manifest and shared dependency lock.

```sh
./print_targets.py
export BOARD=zero3  # Replace with the new board ID
make check-locks
make image TEST_BOOT=1 TEST_GROW=1
make verify
```

Add the board ID to `matrix.board` in the [GitHub Actions workflow](../.github/workflows/build.yml).
