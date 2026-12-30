# PiKVM ZERO 3 boot script.
echo "PiKVM: ZERO 3 boot script on ${devtype} ${devnum}"
setenv load_addr 0x9000000
# Decompress directly at booti's 2 MiB-aligned destination (Image text_offset=0).
setenv kernel_addr_r 0x02000000
# Direct kernel boot (no initramfs): resolve the third GPT partition.
part uuid ${devtype} ${devnum}:3 rootuuid || exit 1
setenv rootdev PARTUUID=${rootuuid}
# The BSP DTB name differs from U-Boot's own mainline control DTB.
setenv fdtfile rockchip/rk3566-radxa-zero3.dtb
setenv serialcon ttyS2
setenv verbosity 4

test -n "${distro_bootpart}" || setenv distro_bootpart 1

# Preserve automatic uInitrd detection on cards with an older bootEnv.txt.
setenv use_initrd auto
if load ${devtype} ${devnum}:${distro_bootpart} ${load_addr} bootEnv.txt; then
    echo "Importing ZERO 3 boot environment"
    env import -t -r ${load_addr} ${filesize} || exit 1
fi

# pacman may retain a customized bootEnv.txt from the FIQ-based image.
if test "${serialcon}" = "ttyFIQ0"; then setenv serialcon ttyS2; fi
setenv bootargs "root=${rootdev} rootwait rootfstype=ext4 earlycon=uart8250,mmio32,0xfe660000 console=tty1 console=${serialcon},1500000n8 consoleblank=0 loglevel=${verbosity} ${extraargs}"

echo "PiKVM: loading Image and ${fdtfile}, root=${rootdev}"
# Keep the compressed source clear of the script and the 64 MiB destination.
if load ${devtype} ${devnum}:${distro_bootpart} ${load_addr} Image.lz4; then
    unlz4 ${load_addr} ${kernel_addr_r} 0x04000000 || exit 1
else
    load ${devtype} ${devnum}:${distro_bootpart} ${kernel_addr_r} Image || exit 1
fi
load ${devtype} ${devnum}:${distro_bootpart} ${fdt_addr_r} dtb/${fdtfile} || exit 1
fdt addr ${fdt_addr_r} || exit 1
fdt resize 65536 || exit 1
# Optional field recovery for marginal media. UHS negotiation is the default.
if test "${sd_safe}" = "1"; then
    fdt rm /mmc@fe2b0000 pikvm,sd-io-domain
    fdt rm /mmc@fe2b0000 sd-uhs-sdr104
    fdt set /mmc@fe2b0000 no-1-8-v
    fdt set /mmc@fe2b0000 max-frequency <50000000>
fi
if load ${devtype} ${devnum}:${distro_bootpart} ${load_addr} overlay-user/radxa-zero3-lt6911c.dtbo; then
    echo "Applying LT6911C device-tree overlay"
    fdt apply ${load_addr} || exit 1
fi

echo "PiKVM: starting RK3566 Linux"
if test "${use_initrd}" != "no" && load ${devtype} ${devnum}:${distro_bootpart} ${ramdisk_addr_r} uInitrd; then
    booti ${kernel_addr_r} ${ramdisk_addr_r} ${fdt_addr_r}
else
    booti ${kernel_addr_r} - ${fdt_addr_r}
fi
